// homeroost.m — macOS 15.8.x HomeKit remote hub capability shim for com.apple.homed
// Pure Objective-C runtime swizzling (no MobileSubstrate dependency).
// Scoped to the local HMDDeviceCapabilities singleton so remote non-hub devices stay untouched.

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <stdlib.h>
#import <string.h>
#import <unistd.h>

#define DYLD_INTERPOSE(_replacement, _replacee)                                 \
    __attribute__((used)) static struct {                                       \
        const void *replacement;                                                \
        const void *replacee;                                                   \
    } _interpose_##_replacee __attribute__((section("__DATA,__interpose"))) = { \
        (const void *)(unsigned long)&_replacement,                             \
        (const void *)(unsigned long)&_replacee                                 \
    };

static os_log_t gLog = NULL;
static dispatch_once_t gLogOnce;
static dispatch_once_t gInstallOnce;
static dispatch_once_t gMutateLocalCapsOnce;
static __unsafe_unretained id gLocalCaps = nil;
static __thread BOOL tInitializingLocalCaps = NO;
static __thread BOOL tSpoofAppleTVProductInfo = NO;
static id gSpoofedAppleTVProductInfo = nil;
static dispatch_once_t gSpoofProductInfoOnce;

static id (*gOrigDeviceCapabilities)(id, SEL) = NULL;
static id (*gOrigProductInfo)(id, SEL) = NULL;
static id (*gOrigCreateCurrentResidentCapabilities)(id, SEL) = NULL;
static void (*gOrigAddCurrentResidentDeviceToHomes)(id, SEL, id) = NULL;
static id (*gOrigHKVersionCurrent)(id, SEL) = NULL;
static id (*gOrigDomainDataPairsPayload)(id, SEL) = NULL;
static void (*gOrigCreateResidentRouter)(id, SEL, id) = NULL;
static id gOverriddenHKVersion = nil;
static dispatch_once_t gHKVersionOverrideOnce;
static NSDictionary *gEmptyDDPPayload = nil;
static dispatch_once_t gEmptyDDPPayloadOnce;

typedef BOOL (*BoolIMP)(id, SEL);
typedef BOOL (*BundleLoadErrIMP)(id, SEL, NSError *__autoreleasing *);
typedef NSUInteger (*UIntIMP)(id, SEL);
typedef NSArray *(*FindResidentsIMP)(id, SEL, id, BOOL *);
typedef void (*SetHubStateIMP)(id, SEL, NSUInteger);
typedef void (*VoidIMP)(id, SEL);
typedef void (*UpdatePrimaryIMP)(id, SEL, id, NSUInteger);

static BoolIMP gOrigIsResidentCapable = NULL;
static BoolIMP gOrigIsRemoteGatewayCapable = NULL;
static BoolIMP gOrigSupportsHomeHub = NULL;
static BoolIMP gOrigSupportsResidentSelection = NULL;
static BoolIMP gOrigSupportsResidentActionSetStateEvaluation = NULL;
static BoolIMP gOrigSupportsResidentFirstAccessoryCommunication = NULL;
static BoolIMP gOrigSupportsResidentFirmwareUpdate = NULL;
static BoolIMP gOrigSupportsNativeMatter = NULL;
static BoolIMP gOrigSupportsEventLog = NULL;
static BoolIMP gOrigSupportsWakeOnLAN = NULL;

static BoolIMP gOrigLocalDSIsResidentCapable = NULL;
static BoolIMP gOrigRoarV3DSIsResidentCapable = NULL;
static BoolIMP gOrigRoarDSIsResidentCapable = NULL;
static BoolIMP gOrigHomeManagerIsResidentCapable = NULL;
static BoolIMP gOrigHomeManagerIsResidentEnabled = NULL;
static UIntIMP gOrigHomeManagerResidentEnabledState = NULL;

static BoolIMP gOrigBundleLoad = NULL;
static BundleLoadErrIMP gOrigBundleLoadAndReturnError = NULL;

static FindResidentsIMP gOrigFindResidents = NULL;
static SetHubStateIMP gOrigSetHomeHubState = NULL;
static VoidIMP gOrigStartActingAsResident = NULL;
static UpdatePrimaryIMP gOrigUpdatePrimaryResident = NULL;

static os_log_t hk_log(void) {
    dispatch_once(&gLogOnce, ^{
        gLog = os_log_create("dev.anhpham.homeroost", "shim");
    });
    return gLog;
}

static BOOL hk_is_killswitch_active(void) {
    const char *envDisable = getenv("HOMEROOST_DISABLE");
    if (envDisable && strcmp(envDisable, "1") == 0) {
        return YES;
    }
    if (access("/tmp/homeroost.disable", F_OK) == 0) {
        return YES;
    }
    return NO;
}

static BOOL hk_is_target_process(void) {
    const char *prog = getprogname();
    const char *testMode = getenv("HOMEROOST_TEST_MODE");
    BOOL isTarget = (prog && strcmp(prog, "homed") == 0) || (testMode && strcmp(testMode, "1") == 0);
    return isTarget && !hk_is_killswitch_active();
}

static BOOL hk_bool_msg(id obj, const char *selName) {
    if (!obj) return NO;
    SEL sel = sel_registerName(selName);
    if (![obj respondsToSelector:sel]) return NO;
    return ((BOOL (*)(id, SEL))objc_msgSend)(obj, sel);
}

static BOOL hk_is_user_disabled(void) {
    @try {
        return [[NSUserDefaults standardUserDefaults] boolForKey:@"HomeRoostDisabled"];
    } @catch (NSException *ex) {
        (void)ex;
        return NO;
    }
}

static void hk_mutate_local_caps_model(id caps) {
    if (!caps) return;

    BOOL beforeRes = hk_bool_msg(caps, "isResidentCapable");
    BOOL beforeGw = hk_bool_msg(caps, "isRemoteGatewayCapable");
    BOOL beforeHub = hk_bool_msg(caps, "supportsHomeHub");

    Ivar modelIvar = class_getInstanceVariable([caps class], "_objectModel");
    id model = modelIvar ? object_getIvar(caps, modelIvar) : nil;
    if (!model) {
        os_log_error(hk_log(), "[homeroost] _objectModel ivar missing on local HMDDeviceCapabilities");
        return;
    }

    NSDictionary *validProps = nil;
    Class modelCls = [model class];
    SEL propsSel = sel_registerName("properties");
    if ([modelCls respondsToSelector:propsSel]) {
        @try {
            validProps = ((id (*)(id, SEL))objc_msgSend)(modelCls, propsSel);
        } @catch (NSException *ex) {
            os_log_error(hk_log(), "[homeroost] +[HMDDeviceCapabilitiesModel properties] threw: %{public}@", ex);
        }
    }

    NSArray<NSString *> *keys = @[
        @"residentCapable",
        @"remoteGatewayCapable",
        @"supportsHomeHub",
        @"supportsResidentFirstAccessoryCommunication",
        @"supportsResidentFirmwareUpdate",
        @"supportsWakeOnLAN",
        @"supportsCHIP",
        @"supportsModernTransport",
        @"supportsKeyTransferServer",
        @"supportsKeyTransferClient",
    ];

    NSMutableArray<NSString *> *applied = [NSMutableArray array];
    NSMutableArray<NSString *> *skipped = [NSMutableArray array];

    for (NSString *key in keys) {
        if (validProps && validProps[key] == nil) {
            [skipped addObject:key];
            continue;
        }
        @try {
            [model setValue:@YES forKey:key];
            [applied addObject:key];
        } @catch (NSException *ex) {
            [skipped addObject:[NSString stringWithFormat:@"%@(%@)", key, ex.name]];
        }
    }

    BOOL afterRes = hk_bool_msg(caps, "isResidentCapable");
    BOOL afterGw = hk_bool_msg(caps, "isRemoteGatewayCapable");
    BOOL afterHub = hk_bool_msg(caps, "supportsHomeHub");

    os_log(hk_log(),
           "[homeroost] local HMDDeviceCapabilities model mutated: applied=[%{public}@] skipped=[%{public}@] "
           "before(res=%d,gw=%d,hub=%d) -> after(res=%d,gw=%d,hub=%d)",
           [applied componentsJoinedByString:@","],
           [skipped componentsJoinedByString:@","],
           beforeRes, beforeGw, beforeHub,
           afterRes, afterGw, afterHub);
}

static id hook_deviceCapabilities(id self, SEL _cmd) {
    tInitializingLocalCaps = YES;
    id caps = gOrigDeviceCapabilities(self, _cmd);
    tInitializingLocalCaps = NO;

    if (caps) {
        dispatch_once(&gMutateLocalCapsOnce, ^{
            gLocalCaps = caps;
            hk_mutate_local_caps_model(caps);
        });
    }
    return caps;
}

static BOOL hk_is_local_caps(id self) {
    return (!tInitializingLocalCaps && gLocalCaps != nil && self == gLocalCaps);
}

#define DEFINE_LOCAL_CAP_HOOK(NAME, ORIG_VAR)                                \
    static BOOL NAME(id self, SEL _cmd) {                                    \
        if (hk_is_local_caps(self)) {                                        \
            return YES;                                                      \
        }                                                                    \
        return ORIG_VAR ? ORIG_VAR(self, _cmd) : NO;                         \
    }

DEFINE_LOCAL_CAP_HOOK(hook_isResidentCapable, gOrigIsResidentCapable)
DEFINE_LOCAL_CAP_HOOK(hook_isRemoteGatewayCapable, gOrigIsRemoteGatewayCapable)
DEFINE_LOCAL_CAP_HOOK(hook_supportsHomeHub, gOrigSupportsHomeHub)
DEFINE_LOCAL_CAP_HOOK(hook_supportsResidentSelection, gOrigSupportsResidentSelection)
DEFINE_LOCAL_CAP_HOOK(hook_supportsResidentActionSetStateEvaluation, gOrigSupportsResidentActionSetStateEvaluation)
DEFINE_LOCAL_CAP_HOOK(hook_supportsResidentFirstAccessoryCommunication, gOrigSupportsResidentFirstAccessoryCommunication)
DEFINE_LOCAL_CAP_HOOK(hook_supportsResidentFirmwareUpdate, gOrigSupportsResidentFirmwareUpdate)
DEFINE_LOCAL_CAP_HOOK(hook_supportsEventLog, gOrigSupportsEventLog)
DEFINE_LOCAL_CAP_HOOK(hook_supportsWakeOnLAN, gOrigSupportsWakeOnLAN)

static BOOL hook_supportsNativeMatter(id self, SEL _cmd) {
    const char *disableMatter = getenv("HOMEROOST_DISABLE_MATTER");
    if (disableMatter && strcmp(disableMatter, "1") == 0) {
        return gOrigSupportsNativeMatter ? gOrigSupportsNativeMatter(self, _cmd) : NO;
    }
    if (hk_is_local_caps(self)) {
        return YES;
    }
    return gOrigSupportsNativeMatter ? gOrigSupportsNativeMatter(self, _cmd) : NO;
}

static BOOL hook_localDS_isResidentCapable(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return YES;
}

static BOOL hook_roarV3DS_isResidentCapable(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return YES;
}

static BOOL hook_roarDS_isResidentCapable(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return YES;
}

static BOOL hook_homeManager_isResidentCapable(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return YES;
}

static BOOL hook_homeManager_isResidentEnabled(id self, SEL _cmd) {
    BOOL orig = gOrigHomeManagerIsResidentEnabled ? gOrigHomeManagerIsResidentEnabled(self, _cmd) : NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        os_log(hk_log(), "[homeroost] -[HMDHomeManager isResidentEnabled] orig=%d -> forcing YES (unless HomeRoostDisabled)", orig);
    });
    if (hk_is_user_disabled()) {
        return orig;
    }
    return YES;
}

static NSUInteger hook_homeManager_residentEnabledState(id self, SEL _cmd) {
    NSUInteger orig = gOrigHomeManagerResidentEnabledState ? gOrigHomeManagerResidentEnabledState(self, _cmd) : 0;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        os_log(hk_log(), "[homeroost] -[HMDHomeManager residentEnabledState] orig=%lu -> forcing 2 (unless HomeRoostDisabled)", (unsigned long)orig);
    });
    if (hk_is_user_disabled()) {
        return orig;
    }
    return 2;
}

static id hook_productInfo(id self, SEL _cmd) {
    if (!tSpoofAppleTVProductInfo) {
        return gOrigProductInfo ? gOrigProductInfo(self, _cmd) : nil;
    }
    dispatch_once(&gSpoofProductInfoOnce, ^{
        id realInfo = gOrigProductInfo ? gOrigProductInfo(self, _cmd) : nil;
        id ver = nil;
        Class swVerCls = objc_getClass("HMFSoftwareVersion");
        if (swVerCls) {
            const char *verEnv = getenv("HOMEROOST_SPOOF_VERSION");
            NSString *verStr = (verEnv && verEnv[0] != '\0')
                ? [NSString stringWithUTF8String:verEnv]
                : @"18.5";
            SEL initVerSel = sel_registerName("initWithVersionString:");
            id allocVer = ((id (*)(id, SEL))objc_msgSend)((id)swVerCls, sel_registerName("alloc"));
            if (allocVer && [allocVer respondsToSelector:initVerSel]) {
                ver = ((id (*)(id, SEL, id))objc_msgSend)(allocVer, initVerSel, verStr);
            }
        }
        if (!ver && realInfo) {
            ver = ((id (*)(id, SEL))objc_msgSend)(realInfo, sel_registerName("softwareVersion"));
        }
        id allocInfo = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("alloc"));
        gSpoofedAppleTVProductInfo = ((id (*)(id, SEL, NSInteger, NSInteger, id))objc_msgSend)(
            allocInfo,
            sel_registerName("initWithPlatform:class:softwareVersion:"),
            4, 4, ver);
        os_log(hk_log(), "[homeroost] built scoped AppleTV HMFProductInfo: %{public}@", gSpoofedAppleTVProductInfo);
    });
    return gSpoofedAppleTVProductInfo ? gSpoofedAppleTVProductInfo : (gOrigProductInfo ? gOrigProductInfo(self, _cmd) : nil);
}

static id hook_homeManager_createCurrentResidentCapabilities(id self, SEL _cmd) {
    if (hk_is_user_disabled()) {
        return gOrigCreateCurrentResidentCapabilities ? gOrigCreateCurrentResidentCapabilities(self, _cmd) : nil;
    }
    tSpoofAppleTVProductInfo = YES;
    id caps = gOrigCreateCurrentResidentCapabilities ? gOrigCreateCurrentResidentCapabilities(self, _cmd) : nil;
    tSpoofAppleTVProductInfo = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        os_log(hk_log(), "[homeroost] createCurrentResidentCapabilities -> %{public}@", caps);
    });
    return caps;
}

static void hook_homeManager_addCurrentResidentDeviceToHomes(id self, SEL _cmd, id homes) {
    NSUInteger count = [homes respondsToSelector:@selector(count)] ? [(NSArray *)homes count] : 0;
    os_log(hk_log(), "[homeroost] -[HMDHomeManager _addCurrentResidentDeviceToHomes:] called with %lu home(s)", (unsigned long)count);
    if (gOrigAddCurrentResidentDeviceToHomes) {
        gOrigAddCurrentResidentDeviceToHomes(self, _cmd, homes);
    }
}

static void hk_safe_set_kvc(id obj, NSString *key, id val) {
    if (!obj || !key || !val) return;
    @try {
        [obj setValue:val forKey:key];
    } @catch (NSException *ex) {
        os_log_error(hk_log(), "[homeroost] setValue:forKey:%{public}@ failed: %{public}@", key, ex);
    }
}

static BOOL hk_env_matches_home(const char *envName, NSString *homeUUIDStr, BOOL allowAll) {
    const char *env = getenv(envName);
    if (!env || env[0] == '\0' || !homeUUIDStr) return NO;
    NSString *target = [NSString stringWithUTF8String:env];
    if (allowAll && [target caseInsensitiveCompare:@"ALL"] == NSOrderedSame) {
        return YES;
    }
    return [target caseInsensitiveCompare:homeUUIDStr] == NSOrderedSame;
}

// HOMEROOST_ALL_HOMES: comma-separated home UUIDs, or ALL (1 is kept for old installs).
static BOOL hk_all_homes_includes(NSString *homeUUIDStr) {
    const char *env = getenv("HOMEROOST_ALL_HOMES");
    if (!env || env[0] == '\0' || !homeUUIDStr) return NO;
    for (NSString *item in [[NSString stringWithUTF8String:env] componentsSeparatedByString:@","]) {
        NSString *t = [item stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if ([t isEqualToString:@"1"] || [t caseInsensitiveCompare:@"ALL"] == NSOrderedSame ||
            [t caseInsensitiveCompare:homeUUIDStr] == NSOrderedSame) {
            return YES;
        }
    }
    return NO;
}

// One line per home and homed start, so status.sh and the app can list homes that already have a hub.
static void hk_log_home_with_hub_once(id home, NSString *homeUUIDStr, NSUInteger otherHubs, BOOL joined) {
    static NSMutableSet *seen;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ seen = [NSMutableSet set]; });
    @synchronized (seen) {
        if (!homeUUIDStr || [seen containsObject:homeUUIDStr]) return;
        [seen addObject:homeUUIDStr];
    }
    SEL nameSel = sel_registerName("name");
    id name = [home respondsToSelector:nameSel] ? ((id (*)(id, SEL))objc_msgSend)(home, nameSel) : nil;
    os_log(hk_log(), "[homeroost] home-with-hub uuid=%{public}@ hubs=%lu joined=%d name=%{public}@",
           homeUUIDStr, (unsigned long)otherHubs, joined, [name isKindOfClass:[NSString class]] ? name : @"?");
}

static void hk_sync_persisted_resident_if_enabled(id home, id currentDevice, NSData *rawCapData, NSString *devName) {
    if (!home || !currentDevice || hk_is_user_disabled()) return;

    SEL uuidSel = sel_registerName("uuid");
    NSUUID *homeUUID = [home respondsToSelector:uuidSel] ? ((id (*)(id, SEL))objc_msgSend)(home, uuidSel) : nil;
    if (![homeUUID isKindOfClass:[NSUUID class]]) return;
    NSString *homeUUIDStr = [homeUUID UUIDString];

    BOOL doRemove = hk_env_matches_home("HOMEROOST_REMOVE_PERSISTED_HOME_UUID", homeUUIDStr, YES);
    BOOL doPersist = !doRemove && hk_env_matches_home("HOMEROOST_PERSIST_RESIDENT_HOME_UUID", homeUUIDStr, YES);
    if (!doRemove && !doPersist) return;

    static NSMutableSet<NSString *> *sProcessedHomes = nil;
    static dispatch_once_t sSetOnce;
    dispatch_once(&sSetOnce, ^{
        sProcessedHomes = [NSMutableSet set];
    });
    @synchronized (sProcessedHomes) {
        if ([sProcessedHomes containsObject:homeUUIDStr]) {
            return;
        }
        [sProcessedHomes addObject:homeUUIDStr];
    }

    Class rdCls = objc_getClass("HMDResidentDevice");
    Class hmcCtxCls = objc_getClass("HMCContext");
    if (!rdCls || !hmcCtxCls) return;

    SEL identSel = sel_registerName("identifier");
    NSUUID *devUUID = [currentDevice respondsToSelector:identSel] ? ((id (*)(id, SEL))objc_msgSend)(currentDevice, identSel) : nil;
    SEL deriveSel = sel_registerName("deriveUUIDFromHomeUUID:deviceUUID:");
    if (!devUUID || ![rdCls respondsToSelector:deriveSel]) return;

    NSUUID *residentUUID = ((id (*)(id, SEL, id, id))objc_msgSend)((id)rdCls, deriveSel, homeUUID, devUUID);
    NSUUID *accessoryUUID = ((id (*)(id, SEL, id, id))objc_msgSend)((id)rdCls, deriveSel, residentUUID, devUUID);
    if (!residentUUID || !accessoryUUID) return;

    SEL bsSel = sel_registerName("backingStore");
    id backingStore = [home respondsToSelector:bsSel] ? ((id (*)(id, SEL))objc_msgSend)(home, bsSel) : nil;
    SEL ctxSel = sel_registerName("context");
    id ctx = (backingStore && [backingStore respondsToSelector:ctxSel]) ? ((id (*)(id, SEL))objc_msgSend)(backingStore, ctxSel) : nil;
    SEL syncBlockSel = sel_registerName("unsafeSynchronousBlock:");
    if (!ctx || ![ctx respondsToSelector:syncBlockSel]) {
        os_log_error(hk_log(), "[homeroost] persist helper: backingStore context unavailable for home %{public}@", homeUUIDStr);
        return;
    }

    void (^workBlock)(void) = ^{
        @try {
            SEL findHomeSel = sel_registerName("findHomeWithModelID:");
            id mkfHome = [hmcCtxCls respondsToSelector:findHomeSel]
                ? ((id (*)(id, SEL, id))objc_msgSend)((id)hmcCtxCls, findHomeSel, homeUUID)
                : nil;
            if (!mkfHome) {
                os_log_error(hk_log(), "[homeroost] persist helper: MKFHome not found for %{public}@", homeUUIDStr);
                return;
            }

            if (doRemove) {
                int removed = 0;
                SEL resSel = sel_registerName("residents");
                id residents = [mkfHome respondsToSelector:resSel] ? ((id (*)(id, SEL))objc_msgSend)(mkfHome, resSel) : nil;
                for (id r in [residents copy]) {
                    NSUUID *mid = [r valueForKey:@"modelID"];
                    if ([mid isEqual:residentUUID]) {
                        SEL delSel = sel_registerName("deleteObject:");
                        if ([ctx respondsToSelector:delSel]) {
                            ((void (*)(id, SEL, id))objc_msgSend)(ctx, delSel, r);
                            removed++;
                        }
                    }
                }
                SEL accSel = sel_registerName("accessories");
                id accessories = [mkfHome respondsToSelector:accSel] ? ((id (*)(id, SEL))objc_msgSend)(mkfHome, accSel) : nil;
                for (id a in [accessories copy]) {
                    NSUUID *mid = [a valueForKey:@"modelID"];
                    if ([mid isEqual:accessoryUUID]) {
                        SEL delSel = sel_registerName("deleteObject:");
                        if ([ctx respondsToSelector:delSel]) {
                            ((void (*)(id, SEL, id))objc_msgSend)(ctx, delSel, a);
                            removed++;
                        }
                    }
                }
                NSError *saveErr = nil;
                BOOL saved = NO;
                SEL saveErrSel = sel_registerName("save:");
                SEL saveNoArgSel = sel_registerName("save");
                if ([ctx respondsToSelector:saveErrSel]) {
                    saved = ((BOOL (*)(id, SEL, NSError *__autoreleasing *))objc_msgSend)(ctx, saveErrSel, &saveErr);
                } else if ([ctx respondsToSelector:saveNoArgSel]) {
                    saved = ((BOOL (*)(id, SEL))objc_msgSend)(ctx, saveNoArgSel);
                }
                os_log(hk_log(), "[homeroost] persist helper REMOVED %d object(s) for home %{public}@ saved=%d err=%{public}@",
                       removed, homeUUIDStr, saved, saveErr);
                return;
            }

            // Persist / update MKFAppleMediaAccessory + MKFResident linked 1-to-1
            SEL matAccSel = sel_registerName("materializeOrCreateAccessoriesRelationOfTypeAppleMediaAccessoryWithModelID:createdNew:");
            SEL matResSel = sel_registerName("materializeOrCreateResidentsRelationWithModelID:createdNew:");
            if (![mkfHome respondsToSelector:matAccSel] || ![mkfHome respondsToSelector:matResSel]) {
                os_log_error(hk_log(), "[homeroost] persist helper: materializeOrCreate selectors missing on MKFHome");
                return;
            }

            BOOL accCreated = NO;
            BOOL resCreated = NO;
            id mkfAcc = ((id (*)(id, SEL, id, BOOL *))objc_msgSend)(mkfHome, matAccSel, accessoryUUID, &accCreated);
            id mkfRes = ((id (*)(id, SEL, id, BOOL *))objc_msgSend)(mkfHome, matResSel, residentUUID, &resCreated);
            if (!mkfAcc || !mkfRes) {
                os_log_error(hk_log(), "[homeroost] persist helper: failed materializing acc=%{public}@ res=%{public}@", mkfAcc, mkfRes);
                return;
            }

            const char *verEnv = getenv("HOMEROOST_SPOOF_VERSION");
            NSString *verStr = (verEnv && verEnv[0] != '\0') ? [NSString stringWithUTF8String:verEnv] : @"18.5";
            id swVer = nil;
            Class swVerCls = objc_getClass("HMFSoftwareVersion");
            if (swVerCls) {
                id allocVer = ((id (*)(id, SEL))objc_msgSend)((id)swVerCls, sel_registerName("alloc"));
                SEL initVerSel = sel_registerName("initWithVersionString:");
                if (allocVer && [allocVer respondsToSelector:initVerSel]) {
                    swVer = ((id (*)(id, SEL, id))objc_msgSend)(allocVer, initVerSel, verStr);
                }
            }

            SEL idsIdSel = sel_registerName("idsIdentifier");
            id idsIdentifier = [currentDevice respondsToSelector:idsIdSel] ? ((id (*)(id, SEL))objc_msgSend)(currentDevice, idsIdSel) : nil;
            SEL destSel = sel_registerName("remoteDestinationString");
            id idsDestination = [currentDevice respondsToSelector:destSel] ? ((id (*)(id, SEL))objc_msgSend)(currentDevice, destSel) : nil;

            id room = nil;
            SEL defRoomSel = sel_registerName("defaultRoom");
            if ([mkfHome respondsToSelector:defRoomSel]) {
                room = ((id (*)(id, SEL))objc_msgSend)(mkfHome, defRoomSel);
            }
            if (!room) {
                SEL roomsSel = sel_registerName("rooms");
                id rooms = [mkfHome respondsToSelector:roomsSel] ? ((id (*)(id, SEL))objc_msgSend)(mkfHome, roomsSel) : nil;
                if ([rooms respondsToSelector:@selector(firstObject)]) {
                    room = [rooms firstObject];
                }
            }

            NSDate *now = [NSDate date];
            hk_safe_set_kvc(mkfAcc, @"identifier", [accessoryUUID UUIDString]);
            hk_safe_set_kvc(mkfAcc, @"providedName", devName);
            hk_safe_set_kvc(mkfAcc, @"configuredName", devName);
            hk_safe_set_kvc(mkfAcc, @"manufacturer", @"Apple Inc.");
            hk_safe_set_kvc(mkfAcc, @"initialManufacturer", @"Apple Inc.");
            hk_safe_set_kvc(mkfAcc, @"model", @"MQD22LL/A");
            hk_safe_set_kvc(mkfAcc, @"initialModel", @"MQD22LL/A");
            hk_safe_set_kvc(mkfAcc, @"accessoryCategory", @24);
            hk_safe_set_kvc(mkfAcc, @"initialCategoryIdentifier", @24);
            hk_safe_set_kvc(mkfAcc, @"firmwareVersion", verStr);
            hk_safe_set_kvc(mkfAcc, @"softwareVersion", swVer);
            hk_safe_set_kvc(mkfAcc, @"idsIdentifier", idsIdentifier);
            hk_safe_set_kvc(mkfAcc, @"idsDestination", idsDestination);
            hk_safe_set_kvc(mkfAcc, @"accessoryCapabilities", rawCapData);
            hk_safe_set_kvc(mkfAcc, @"room", room);
            hk_safe_set_kvc(mkfAcc, @"writerTimestamp", now);

            hk_safe_set_kvc(mkfRes, @"name", devName);
            hk_safe_set_kvc(mkfRes, @"idsIdentifier", idsIdentifier);
            hk_safe_set_kvc(mkfRes, @"idsDestination", idsDestination);
            hk_safe_set_kvc(mkfRes, @"residentCapabilities", rawCapData);
            hk_safe_set_kvc(mkfRes, @"reachable", @YES);
            hk_safe_set_kvc(mkfRes, @"appleMediaAccessory", mkfAcc);
            hk_safe_set_kvc(mkfRes, @"writerTimestamp", now);
            hk_safe_set_kvc(mkfAcc, @"resident", mkfRes);

            NSError *saveErr = nil;
            BOOL saved = NO;
            SEL saveErrSel = sel_registerName("save:");
            SEL saveNoArgSel = sel_registerName("save");
            if ([ctx respondsToSelector:saveErrSel]) {
                saved = ((BOOL (*)(id, SEL, NSError *__autoreleasing *))objc_msgSend)(ctx, saveErrSel, &saveErr);
            } else if ([ctx respondsToSelector:saveNoArgSel]) {
                saved = ((BOOL (*)(id, SEL))objc_msgSend)(ctx, saveNoArgSel);
            }
            os_log(hk_log(),
                   "[homeroost] persist helper saved=%d home=%{public}@ accCreated=%d resCreated=%d capBytes=%lu err=%{public}@",
                   saved, homeUUIDStr, accCreated, resCreated,
                   (unsigned long)(rawCapData ? rawCapData.length : 0), saveErr);
        } @catch (NSException *ex) {
            os_log_error(hk_log(), "[homeroost] persist helper exception: %{public}@", ex);
        }
    };

    ((void (*)(id, SEL, void (^)(void)))objc_msgSend)(ctx, syncBlockSel, workBlock);
}

static NSArray *hook_roarBackingStore_findResidents(id self, SEL _cmd, id currentDevice, BOOL *outHasResidents) {
    NSArray *orig = gOrigFindResidents ? gOrigFindResidents(self, _cmd, currentDevice, outHasResidents) : @[];
    if (hk_is_user_disabled() || !currentDevice) {
        return orig;
    }

    id home = nil;
    SEL homeSel = sel_registerName("home");
    if ([self respondsToSelector:homeSel]) {
        home = ((id (*)(id, SEL))objc_msgSend)(self, homeSel);
    }
    if (!home || !hk_bool_msg(home, "isOwnerUser")) {
        return orig;
    }

    // Handle explicit removal even if orig already contains a persisted resident
    const char *removeEnv = getenv("HOMEROOST_REMOVE_PERSISTED_HOME_UUID");
    if (removeEnv && removeEnv[0] != '\0') {
        hk_sync_persisted_resident_if_enabled(home, currentDevice, nil, @"Mac mini");
    }

    // Homes with another hub (Apple TV, HomePod) stay untouched unless picked in HOMEROOST_ALL_HOMES.
    NSUInteger otherHubs = 0;
    for (id r in orig) {
        if (!hk_bool_msg(r, "isCurrentDevice")) otherHubs++;
    }
    SEL uuidSel = sel_registerName("uuid");
    id homeUUID = [home respondsToSelector:uuidSel] ? ((id (*)(id, SEL))objc_msgSend)(home, uuidSel) : nil;
    NSString *homeUUIDStr = [homeUUID isKindOfClass:[NSUUID class]] ? [homeUUID UUIDString] : nil;
    if (otherHubs > 0) {
        BOOL joined = hk_all_homes_includes(homeUUIDStr);
        hk_log_home_with_hub_once(home, homeUUIDStr, otherHubs, joined);
        if (!joined) return orig;
    }

    // Check if currentDevice is already in orig
    for (id r in orig) {
        if (hk_bool_msg(r, "isCurrentDevice")) {
            return orig;
        }
    }

    NSData *rawCapData = nil;
    @try {
        SEL hmSel = sel_registerName("homeManager");
        id hm = [home respondsToSelector:hmSel] ? ((id (*)(id, SEL))objc_msgSend)(home, hmSel) : nil;
        SEL ccSel = sel_registerName("capabilitiesController");
        id cc = (hm && [hm respondsToSelector:ccSel]) ? ((id (*)(id, SEL))objc_msgSend)(hm, ccSel) : nil;
        SEL rcSel = sel_registerName("currentResidentCapabilities");
        id rc = (cc && [cc respondsToSelector:rcSel]) ? ((id (*)(id, SEL))objc_msgSend)(cc, rcSel) : nil;
        SEL pbSel = sel_registerName("pbCapabilities");
        id pb = (rc && [rc respondsToSelector:pbSel]) ? ((id (*)(id, SEL))objc_msgSend)(rc, pbSel) : nil;
        SEL dataSel = sel_registerName("data");
        if (pb && [pb respondsToSelector:dataSel]) {
            rawCapData = ((id (*)(id, SEL))objc_msgSend)(pb, dataSel);
        }
    } @catch (NSException *ex) {
        os_log_error(hk_log(), "[homeroost] failed reading rawCapabilities: %{public}@", ex);
    }

    NSString *devName = @"Mac mini";
    SEL nameSel = sel_registerName("name");
    if ([currentDevice respondsToSelector:nameSel]) {
        id n = ((id (*)(id, SEL))objc_msgSend)(currentDevice, nameSel);
        if ([n isKindOfClass:[NSString class]] && [(NSString *)n length] > 0) {
            devName = n;
        }
    }

    // Opt-in CoreData/CloudKit persistence for a targeted home UUID
    // Persisted records sync to everyone in the home, so a home with another hub needs its own UUID, not ALL.
    if (otherHubs == 0 || hk_env_matches_home("HOMEROOST_PERSIST_RESIDENT_HOME_UUID", homeUUIDStr, NO)) {
        hk_sync_persisted_resident_if_enabled(home, currentDevice, rawCapData, devName);
    }

    Class rdCls = objc_getClass("HMDResidentDevice");
    if (!rdCls) {
        return orig;
    }

    id res = nil;
    @try {
        id allocRD = ((id (*)(id, SEL))objc_msgSend)((id)rdCls, sel_registerName("alloc"));
        SEL initFullSel = sel_registerName("initWithDevice:home:name:rawCapabilities:messageAddress:deviceIRKData:");
        if (allocRD && [allocRD respondsToSelector:initFullSel]) {
            res = ((id (*)(id, SEL, id, id, id, id, id, id))objc_msgSend)(
                allocRD, initFullSel, currentDevice, home, devName, rawCapData, nil, nil);
        }
        if (res) {
            SEL identSel = sel_registerName("identifier");
            id existingId = [res respondsToSelector:identSel] ? ((id (*)(id, SEL))objc_msgSend)(res, identSel) : nil;
            if (!existingId) {
                SEL deriveSel = sel_registerName("deriveUUIDFromHomeUUID:deviceUUID:");
                SEL uuidSel = sel_registerName("uuid");
                id homeUUID = [home respondsToSelector:uuidSel] ? ((id (*)(id, SEL))objc_msgSend)(home, uuidSel) : nil;
                id devUUID = [currentDevice respondsToSelector:identSel] ? ((id (*)(id, SEL))objc_msgSend)(currentDevice, identSel) : nil;
                id derived = nil;
                if (homeUUID && devUUID && [rdCls respondsToSelector:deriveSel]) {
                    derived = ((id (*)(id, SEL, id, id))objc_msgSend)((id)rdCls, deriveSel, homeUUID, devUUID);
                }
                SEL setIdentSel = sel_registerName("setIdentifier:");
                if ((derived || devUUID) && [res respondsToSelector:setIdentSel]) {
                    ((void (*)(id, SEL, id))objc_msgSend)(res, setIdentSel, derived ? derived : devUUID);
                }
            }
            SEL setEnSel = sel_registerName("setEnabled:");
            if ([res respondsToSelector:setEnSel]) ((void (*)(id, SEL, BOOL))objc_msgSend)(res, setEnSel, YES);
            SEL setReachSel = sel_registerName("setReachable:");
            if ([res respondsToSelector:setReachSel]) ((void (*)(id, SEL, BOOL))objc_msgSend)(res, setReachSel, YES);
            SEL setIdsReachSel = sel_registerName("setReachableByIDS:");
            if ([res respondsToSelector:setIdsReachSel]) ((void (*)(id, SEL, BOOL))objc_msgSend)(res, setIdsReachSel, YES);
        }
    } @catch (NSException *ex) {
        os_log_error(hk_log(), "[homeroost] failed synthesizing HMDResidentDevice: %{public}@", ex);
        return orig;
    }

    if (!res) {
        return orig;
    }

    if (outHasResidents) {
        *outHasResidents = YES;
    }
    SEL setHasAnySel = sel_registerName("setHasAnyResident:");
    if ([self respondsToSelector:setHasAnySel]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(self, setHasAnySel, YES);
    }

    os_log(hk_log(),
           "[homeroost] findResidents injected local HMDResidentDevice (origCount=%lu, isCurrent=%d, enabled=%d, reachable=%d, rawCapBytes=%lu)",
           (unsigned long)orig.count,
           hk_bool_msg(res, "isCurrentDevice"),
           hk_bool_msg(res, "isEnabled"),
           hk_bool_msg(res, "isReachable"),
           (unsigned long)(rawCapData ? rawCapData.length : 0));

    NSMutableArray *combined = [NSMutableArray arrayWithArray:orig];
    [combined addObject:res];
    return [combined copy];
}

static void hook_home_setHomeHubState(id self, SEL _cmd, NSUInteger state) {
    os_log(hk_log(), "[homeroost] -[HMDHome setHomeHubState:%lu] (0=NotAvail, 1=Disconn, 2=Connected)", (unsigned long)state);
    if (gOrigSetHomeHubState) {
        gOrigSetHomeHubState(self, _cmd, state);
    }
}

static void hook_roarV3_startActingAsResident(id self, SEL _cmd) {
    os_log(hk_log(), "[homeroost] -[HMDResidentDeviceManagerRoarV3 _startActingAsResident] entered!");
    if (gOrigStartActingAsResident) {
        gOrigStartActingAsResident(self, _cmd);
    }
}

static void hook_roarV3_updatePrimaryResident(id self, SEL _cmd, id uuid, NSUInteger actions) {
    os_log(hk_log(), "[homeroost] -[HMDResidentDeviceManagerRoarV3 updatePrimaryResidentWithUUID:%{public}@ actions:%lu]",
           uuid ? @"<UUID>" : @"nil", (unsigned long)actions);
    if (gOrigUpdatePrimaryResident) {
        gOrigUpdatePrimaryResident(self, _cmd, uuid, actions);
    }
}

static id hook_homeKitVersion_currentVersion(id self, SEL _cmd) {
    id orig = gOrigHKVersionCurrent ? gOrigHKVersionCurrent(self, _cmd) : nil;
    if (hk_is_user_disabled()) {
        return orig;
    }
    const char *verEnv = getenv("HOMEROOST_HK_VERSION");
    if (!verEnv || verEnv[0] == '\0') {
        return orig;
    }
    dispatch_once(&gHKVersionOverrideOnce, ^{
        NSString *verStr = [NSString stringWithUTF8String:verEnv];
        SEL initSel = sel_registerName("initWithVersionString:");
        id allocVer = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("alloc"));
        if (allocVer && [allocVer respondsToSelector:initSel]) {
            gOverriddenHKVersion = ((id (*)(id, SEL, id))objc_msgSend)(allocVer, initSel, verStr);
            os_log(hk_log(), "[homeroost] +[HMDHomeKitVersion currentVersion] overridden (experimental) -> %{public}@", gOverriddenHKVersion);
        }
    });
    return gOverriddenHKVersion ? gOverriddenHKVersion : orig;
}

static id hook_statusChannel_domainDataPairsPayload(id self, SEL _cmd) {
    id orig = gOrigDomainDataPairsPayload ? gOrigDomainDataPairsPayload(self, _cmd) : nil;
    if (([orig isKindOfClass:[NSDictionary class]] && [(NSDictionary *)orig count] > 0) || hk_is_user_disabled()) {
        return orig;
    }
    const char *disableFix = getenv("HOMEROOST_DISABLE_DDP_FIX");
    if (disableFix && strcmp(disableFix, "1") == 0) {
        return orig;
    }
    dispatch_once(&gEmptyDDPPayloadOnce, ^{
        typedef CFDataRef (*OPACKEncoderFn)(CFTypeRef, uint32_t, int *);
        void *cu = dlopen("/System/Library/PrivateFrameworks/CoreUtils.framework/CoreUtils", RTLD_LAZY);
        OPACKEncoderFn encoder = cu ? (OPACKEncoderFn)dlsym(cu, "OPACKEncoderCreateData") : NULL;
        if (encoder) {
            int err = 0;
            CFDataRef cfData = encoder((__bridge CFTypeRef)@{}, 8, &err);
            if (cfData && err == 0) {
                NSData *data = CFBridgingRelease(cfData);
                gEmptyDDPPayload = @{@"ddp": data};
                os_log(hk_log(), "[homeroost] built empty OPACK ddp payload (%lu bytes) for StatusKit", (unsigned long)data.length);
            } else if (cfData) {
                CFRelease(cfData);
                os_log_error(hk_log(), "[homeroost] OPACKEncoderCreateData failed (err=%d)", err);
            }
        }
    });
    return gEmptyDDPPayload ? gEmptyDDPPayload : orig;
}

static BOOL hk_swizzle_instance(Class cls, const char *selName, IMP replacement, IMP *outOrig) {
    if (!cls) return NO;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) {
        os_log(hk_log(), "[homeroost] method not found: -[%{public}s %{public}s]", class_getName(cls), selName);
        return NO;
    }
    const char *types = method_getTypeEncoding(m);
    IMP orig = class_replaceMethod(cls, sel, replacement, types);
    if (!orig) {
        orig = method_getImplementation(m);
    }
    if (outOrig) *outOrig = orig;
    return YES;
}

static BOOL hk_swizzle_class(Class cls, const char *selName, IMP replacement, IMP *outOrig) {
    if (!cls) return NO;
    Class meta = object_getClass((id)cls);
    SEL sel = sel_registerName(selName);
    Method m = class_getClassMethod(cls, sel);
    if (!m) {
        os_log(hk_log(), "[homeroost] method not found: +[%{public}s %{public}s]", class_getName(cls), selName);
        return NO;
    }
    const char *types = method_getTypeEncoding(m);
    IMP orig = class_replaceMethod(meta, sel, replacement, types);
    if (!orig) {
        orig = method_getImplementation(m);
    }
    if (outOrig) *outOrig = orig;
    return YES;
}

// Without RoarV3 (macOS 14), discovery only asks other devices, so a lone Mac is never elected.
static void (*gOrigStartRetryTimer)(id, SEL) = NULL;

static id hk_msg_id(id obj, const char *selName) {
    SEL sel = sel_registerName(selName);
    return [obj respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(obj, sel) : nil;
}

static id hk_lone_local_resident(id manager) {
    if (hk_is_user_disabled() || hk_is_killswitch_active()) return nil;
    if (!hk_bool_msg(hk_msg_id(manager, "home"), "isOwnerUser")) return nil;
    if (hk_msg_id(manager, "primaryResidentDevice")) return nil;
    id residents = hk_msg_id(manager, "residentDevices");
    if (![residents respondsToSelector:@selector(count)] || [(NSArray *)residents count] != 1) return nil;
    id only = nil;
    for (id r in residents) only = r;
    return hk_bool_msg(only, "isCurrentDevice") ? only : nil;
}

static void hook_discovery_startRetryTimer(id self, SEL _cmd) {
    if (gOrigStartRetryTimer) {
        gOrigStartRetryTimer(self, _cmd);
    }
    @try {
        id local = hk_lone_local_resident(hk_msg_id(self, "delegate"));
        SEL done = sel_registerName("completedDiscoveryWithPrimaryResident:primaryResidentGenerationID:error:");
        if (local && [self respondsToSelector:done]) {
            os_log(hk_log(), "[homeroost] primary discovery failed; electing this Mac as the only resident");
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(self, done, local, nil, nil);
        }
    } @catch (NSException *ex) {
        os_log_error(hk_log(), "[homeroost] lone-resident election failed: %{public}@", ex.reason);
    }
}

// An Apple TV knows its own accessory and never opens an event client to itself. This Mac does not,
// so its persisted media accessory got a resident client that messages ourselves every ~2 minutes.
static BOOL hk_accessory_is_this_mac(id controller, id accessoryUUID) {
    @try {
        Ivar dsIvar = class_getInstanceVariable(object_getClass(controller), "_dataSource");
        id ds = dsIvar ? object_getIvar(controller, dsIvar) : nil;
        SEL devSel = sel_registerName("deviceForAccessoryUUID:forRemoteEventRouterClientController:");
        if (!accessoryUUID || ![ds respondsToSelector:devSel]) return NO;
        id device = ((id (*)(id, SEL, id, id))objc_msgSend)(ds, devSel, accessoryUUID, controller);
        return hk_bool_msg(device, "isCurrentDevice");
    } @catch (NSException *ex) {
        os_log_error(hk_log(), "[homeroost] accessory self-check failed: %{public}@", ex);
        return NO;
    }
}

static void hook_rerController_createResidentRouter(id self, SEL _cmd, id accessoryUUID) {
    if (!hk_is_user_disabled() && hk_accessory_is_this_mac(self, accessoryUUID)) {
        os_log(hk_log(), "[homeroost] skipped event router to this Mac's own accessory %{public}@", accessoryUUID);
        return;
    }
    if (gOrigCreateResidentRouter) gOrigCreateResidentRouter(self, _cmd, accessoryUUID);
}

static void hk_install_hooks_if_ready(void) {
    Class capsCls = objc_getClass("HMDDeviceCapabilities");
    if (!capsCls) return;

    dispatch_once(&gInstallOnce, ^{
        int hooked = 0;

        if (hk_swizzle_class(capsCls, "deviceCapabilities", (IMP)hook_deviceCapabilities, (IMP *)&gOrigDeviceCapabilities)) hooked++;
        if (hk_swizzle_instance(capsCls, "isResidentCapable", (IMP)hook_isResidentCapable, (IMP *)&gOrigIsResidentCapable)) hooked++;
        if (hk_swizzle_instance(capsCls, "isRemoteGatewayCapable", (IMP)hook_isRemoteGatewayCapable, (IMP *)&gOrigIsRemoteGatewayCapable)) hooked++;
        if (hk_swizzle_instance(capsCls, "supportsHomeHub", (IMP)hook_supportsHomeHub, (IMP *)&gOrigSupportsHomeHub)) hooked++;
        if (hk_swizzle_instance(capsCls, "supportsResidentSelection", (IMP)hook_supportsResidentSelection, (IMP *)&gOrigSupportsResidentSelection)) hooked++;
        if (hk_swizzle_instance(capsCls, "supportsResidentActionSetStateEvaluation", (IMP)hook_supportsResidentActionSetStateEvaluation, (IMP *)&gOrigSupportsResidentActionSetStateEvaluation)) hooked++;
        if (hk_swizzle_instance(capsCls, "supportsResidentFirstAccessoryCommunication", (IMP)hook_supportsResidentFirstAccessoryCommunication, (IMP *)&gOrigSupportsResidentFirstAccessoryCommunication)) hooked++;
        if (hk_swizzle_instance(capsCls, "supportsResidentFirmwareUpdate", (IMP)hook_supportsResidentFirmwareUpdate, (IMP *)&gOrigSupportsResidentFirmwareUpdate)) hooked++;
        if (hk_swizzle_instance(capsCls, "supportsNativeMatter", (IMP)hook_supportsNativeMatter, (IMP *)&gOrigSupportsNativeMatter)) hooked++;
        if (hk_swizzle_instance(capsCls, "supportsEventLog", (IMP)hook_supportsEventLog, (IMP *)&gOrigSupportsEventLog)) hooked++;
        if (hk_swizzle_instance(capsCls, "supportsWakeOnLAN", (IMP)hook_supportsWakeOnLAN, (IMP *)&gOrigSupportsWakeOnLAN)) hooked++;

        Class localDS = objc_getClass("HMDHomeLocalDeviceCapabilitiesDataSource");
        if (hk_swizzle_instance(localDS, "isResidentCapable", (IMP)hook_localDS_isResidentCapable, (IMP *)&gOrigLocalDSIsResidentCapable)) hooked++;

        Class roarV3DS = objc_getClass("HMDDefaultResidentDeviceManagerRoarV3DataSource");
        if (hk_swizzle_instance(roarV3DS, "isResidentCapable", (IMP)hook_roarV3DS_isResidentCapable, (IMP *)&gOrigRoarV3DSIsResidentCapable)) hooked++;

        Class roarDS = objc_getClass("HMDDefaultResidentDeviceManagerRoarDataSource");
        if (hk_swizzle_instance(roarDS, "isResidentCapable", (IMP)hook_roarDS_isResidentCapable, (IMP *)&gOrigRoarDSIsResidentCapable)) hooked++;

        Class hmCls = objc_getClass("HMDHomeManager");
        if (hk_swizzle_instance(hmCls, "isResidentCapable", (IMP)hook_homeManager_isResidentCapable, (IMP *)&gOrigHomeManagerIsResidentCapable)) hooked++;
        if (hk_swizzle_instance(hmCls, "isResidentEnabled", (IMP)hook_homeManager_isResidentEnabled, (IMP *)&gOrigHomeManagerIsResidentEnabled)) hooked++;
        if (hk_swizzle_instance(hmCls, "residentEnabledState", (IMP)hook_homeManager_residentEnabledState, (IMP *)&gOrigHomeManagerResidentEnabledState)) hooked++;
        if (hk_swizzle_instance(hmCls, "createCurrentResidentCapabilities", (IMP)hook_homeManager_createCurrentResidentCapabilities, (IMP *)&gOrigCreateCurrentResidentCapabilities)) hooked++;
        if (hk_swizzle_instance(hmCls, "_addCurrentResidentDeviceToHomes:", (IMP)hook_homeManager_addCurrentResidentDeviceToHomes, (IMP *)&gOrigAddCurrentResidentDeviceToHomes)) hooked++;

        Class pinfoCls = objc_getClass("HMFProductInfo");
        if (hk_swizzle_class(pinfoCls, "productInfo", (IMP)hook_productInfo, (IMP *)&gOrigProductInfo)) hooked++;

        Class roarBSCls = objc_getClass("HMDDefaultResidentDeviceManagerRoarBackingStore");
        if (hk_swizzle_instance(roarBSCls, "findResidents:outHasResidents:", (IMP)hook_roarBackingStore_findResidents, (IMP *)&gOrigFindResidents)) hooked++;

        Class homeCls = objc_getClass("HMDHome");
        if (hk_swizzle_instance(homeCls, "setHomeHubState:", (IMP)hook_home_setHomeHubState, (IMP *)&gOrigSetHomeHubState)) hooked++;

        Class roarV3Cls = objc_getClass("HMDResidentDeviceManagerRoarV3");
        if (hk_swizzle_instance(roarV3Cls, "_startActingAsResident", (IMP)hook_roarV3_startActingAsResident, (IMP *)&gOrigStartActingAsResident)) hooked++;
        if (hk_swizzle_instance(roarV3Cls, "updatePrimaryResidentWithUUID:actions:", (IMP)hook_roarV3_updatePrimaryResident, (IMP *)&gOrigUpdatePrimaryResident)) hooked++;

        Class hkVerCls = objc_getClass("HMDHomeKitVersion");
        if (hk_swizzle_class(hkVerCls, "currentVersion", (IMP)hook_homeKitVersion_currentVersion, (IMP *)&gOrigHKVersionCurrent)) hooked++;

        Class statusChanCls = objc_getClass("HMDResidentStatusChannel");
        if (hk_swizzle_instance(statusChanCls, "domainDataPairsPayload", (IMP)hook_statusChannel_domainDataPairsPayload, (IMP *)&gOrigDomainDataPairsPayload)) hooked++;

        if (!objc_getClass("HMDResidentDeviceManagerRoarV3")) {
            Class discoveryCls = objc_getClass("HMDPrimaryResidentDiscoveryManager");
            if (hk_swizzle_instance(discoveryCls, "_startRetryTimer", (IMP)hook_discovery_startRetryTimer, (IMP *)&gOrigStartRetryTimer)) hooked++;
        }

        Class rerCtlCls = objc_getClass("HMDHomeRemoteEventRouterClientController");
        if (hk_swizzle_instance(rerCtlCls, "createResidentRouterForAccessoryUUID:", (IMP)hook_rerController_createResidentRouter, (IMP *)&gOrigCreateResidentRouter)) hooked++;

        os_log(hk_log(), "[homeroost] installed %d hooks in pid=%d (%{public}s)", hooked, getpid(), getprogname());
    });
}

static void hk_add_image_callback(const struct mach_header *mh, intptr_t vmaddr_slide) {
    (void)mh;
    (void)vmaddr_slide;
    hk_install_hooks_if_ready();
}

static BOOL hook_bundle_load(id self, SEL _cmd) {
    BOOL ok = gOrigBundleLoad ? gOrigBundleLoad(self, _cmd) : NO;
    if (ok) {
        hk_install_hooks_if_ready();
    }
    return ok;
}

static BOOL hook_bundle_loadAndReturnError(id self, SEL _cmd, NSError *__autoreleasing *error) {
    BOOL ok = gOrigBundleLoadAndReturnError ? gOrigBundleLoadAndReturnError(self, _cmd, error) : NO;
    if (ok) {
        hk_install_hooks_if_ready();
    }
    return ok;
}

static void *hk_dlopen(const char *path, int mode) {
    void *handle = dlopen(path, mode);
    if (handle && hk_is_target_process()) {
        hk_install_hooks_if_ready();
    }
    return handle;
}
DYLD_INTERPOSE(hk_dlopen, dlopen)

__attribute__((constructor))
static void hk_init(void) {
    const char *prog = getprogname();
    const char *testMode = getenv("HOMEROOST_TEST_MODE");
    BOOL isTarget = (prog && strcmp(prog, "homed") == 0) || (testMode && strcmp(testMode, "1") == 0);
    if (!isTarget) {
        return;
    }

    if (hk_is_killswitch_active()) {
        os_log(hk_log(), "[homeroost] disabled by kill-switch in pid=%d (%{public}s)", getpid(), prog ? prog : "?");
        return;
    }

    os_log(hk_log(), "[homeroost] loaded in pid=%d (%{public}s)", getpid(), prog ? prog : "?");

    if (objc_getClass("HMDDeviceCapabilities") != nil) {
        hk_install_hooks_if_ready();
        return;
    }

    // Swizzle NSBundle load paths in case homed loads HomeKitDaemon via NSBundle
    Class bundleCls = [NSBundle class];
    hk_swizzle_instance(bundleCls, "load", (IMP)hook_bundle_load, (IMP *)&gOrigBundleLoad);
    hk_swizzle_instance(bundleCls, "loadAndReturnError:", (IMP)hook_bundle_loadAndReturnError, (IMP *)&gOrigBundleLoadAndReturnError);

    // Backup for images loaded via other mechanisms; primary triggers are DYLD_INTERPOSE(dlopen) and NSBundle
    _dyld_register_func_for_add_image(hk_add_image_callback);
}
