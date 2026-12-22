// test_shim.m — Baseline, injected, and edge-case verification for libhomeroost.dylib on macOS 15.8.x
//
// CLI flags:
//   --load-via-bundle   Load HomeKitDaemon.framework via NSBundle instead of dlopen()
//   --expect-baseline   Force expected state to baseline (0) even if dylib is inserted

#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>

static BOOL call_bool(id obj, const char *selName) {
    SEL sel = sel_registerName(selName);
    return ((BOOL (*)(id, SEL))objc_msgSend)(obj, sel);
}

static NSInteger call_long(id obj, const char *selName) {
    SEL sel = sel_registerName(selName);
    return ((NSInteger (*)(id, SEL))objc_msgSend)(obj, sel);
}

static id call_id(id obj, const char *selName) {
    SEL sel = sel_registerName(selName);
    return ((id (*)(id, SEL))objc_msgSend)(obj, sel);
}

static int gFailures = 0;

static void check_bool(const char *label, BOOL actual, BOOL expected) {
    if (actual != expected) {
        fprintf(stderr, "FAIL: %s -> got %d, expected %d\n", label, actual, expected);
        gFailures++;
    } else {
        printf("PASS: %s -> %d\n", label, actual);
    }
}

static void check_long(const char *label, NSInteger actual, NSInteger expected) {
    if (actual != expected) {
        fprintf(stderr, "FAIL: %s -> got %ld, expected %ld\n", label, (long)actual, (long)expected);
        gFailures++;
    } else {
        printf("PASS: %s -> %ld\n", label, (long)actual);
    }
}

static BOOL is_macos14(void) {
    return ![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){15, 0, 0}];
}

// Some capability selectors only exist on macOS 15+; on 15+ a missing one is a failure.
static void check_cap(id caps, const char *selName, BOOL expected) {
    char label[160];
    snprintf(label, sizeof(label), "local.%s", selName);
    if (is_macos14() && ![caps respondsToSelector:sel_registerName(selName)]) {
        printf("SKIP: %s not present on this OS\n", label);
        return;
    }
    check_bool(label, call_bool(caps, selName), expected);
}

static void check_hook_binding(const char *clsName, const char *selName, BOOL expectHooked) {
    Class cls = objc_getClass(clsName);
    if (!cls) {
        printf("SKIP: %s not present on this OS\n", clsName);
        return;
    }
    SEL sel = sel_registerName(selName);
    IMP imp = class_getMethodImplementation(cls, sel);
    Dl_info info;
    memset(&info, 0, sizeof(info));
    BOOL inShim = (imp != NULL && dladdr((const void *)imp, &info) != 0 &&
                   info.dli_fname != NULL && strstr(info.dli_fname, "libhomeroost") != NULL);
    char label[160];
    snprintf(label, sizeof(label), "dladdr(%s.%s in libhomeroost)", clsName, selName);
    check_bool(label, inShim, expectHooked);
}

// macOS 14 lone-resident election: fail Apple's real discovery manager, with a stubbed resident manager.
static id gStubElected = nil;
static NSArray *gStubResidents = nil;
static BOOL gStubOwner = YES;
static dispatch_queue_t gStubQueue = nil;
@interface HKStubHome : NSObject
@end
@implementation HKStubHome
- (BOOL)isOwnerUser { return gStubOwner; }
@end
@interface HKStubResident : NSObject
@property BOOL current;
@end
@implementation HKStubResident
- (BOOL)isCurrentDevice { return self.current; }
@end

static id run_discovery(NSArray *residents, BOOL owner) {
    static Class stub = Nil;
    if (!stub) {
        stub = objc_allocateClassPair(objc_getClass("HMDResidentDeviceManagerRoar"), "HKStubRoar", 0);
        HKStubHome *home = [HKStubHome new];
        NSMutableArray *requesters = [NSMutableArray array];
        class_addMethod(stub, sel_registerName("home"), imp_implementationWithBlock(^id(__unused id s) { return home; }), "@@:");
        class_addMethod(stub, sel_registerName("queue"), imp_implementationWithBlock(^id(__unused id s) { return gStubQueue; }), "@@:");
        class_addMethod(stub, sel_registerName("residentDevices"), imp_implementationWithBlock(^id(__unused id s) { return gStubResidents; }), "@@:");
        class_addMethod(stub, sel_registerName("primaryResidentDevice"), imp_implementationWithBlock(^id(__unused id s) { return nil; }), "@@:");
        class_addMethod(stub, sel_registerName("primaryDiscoveryRequesters"), imp_implementationWithBlock(^id(__unused id s) { return requesters; }), "@@:");
        class_addMethod(stub, sel_registerName("handlePrimaryResidentDiscovered:primaryResidentGenerationID:"),
                        imp_implementationWithBlock(^(__unused id s, id d, __unused id g) { gStubElected = d; }), "v@:@@");
        objc_registerClassPair(stub);
        gStubQueue = dispatch_queue_create("stub", DISPATCH_QUEUE_SERIAL);
    }
    gStubElected = nil;
    gStubResidents = residents;
    gStubOwner = owner;
    static id manager = nil;
    if (!manager) manager = class_createInstance(stub, 0);
    id discovery = ((id (*)(id, SEL, id))objc_msgSend)(
        call_id(objc_getClass("HMDPrimaryResidentDiscoveryManager"), "alloc"), sel_registerName("initWithQueue:"), gStubQueue);
    ((void (*)(id, SEL, id))objc_msgSend)(discovery, sel_registerName("setDelegate:"), manager);
    dispatch_sync(gStubQueue, ^{ ((void (*)(id, SEL))objc_msgSend)(discovery, sel_registerName("_startRetryTimer")); });
    dispatch_sync(gStubQueue, ^{});
    ((void (*)(id, SEL))objc_msgSend)(discovery, sel_registerName("_removeRetryTimer"));
    return gStubElected;
}

static void check_lone_election(BOOL expectInjected) {
    if (objc_getClass("HMDResidentDeviceManagerRoarV3")) return;
    HKStubResident *me = [HKStubResident new];
    me.current = YES;
    HKStubResident *other = [HKStubResident new];
    check_bool("election.loneOwnerElectsSelf", run_discovery(@[me], YES) == me, expectInjected);
    check_bool("election.otherResidentPresent", run_discovery(@[me, other], YES) != nil, NO);
    check_bool("election.onlyResidentIsRemote", run_discovery(@[other], YES) != nil, NO);
    check_bool("election.notOwner", run_discovery(@[me], NO) != nil, NO);
}

// Resident event router (#12): Apple's real controller with stub collaborators. A resident client
// for this Mac's own accessory messages itself forever, so it must not be created.
static int gRouterClientsMade = 0;
static BOOL gRouterDeviceIsSelf = NO;

@interface HKRouterStub : NSObject
@end
@implementation HKRouterStub
- (BOOL)isCurrentDevice { return gRouterDeviceIsSelf; }
- (id)deviceForAccessoryUUID:(id)uuid forRemoteEventRouterClientController:(id)c { return self; }
- (BOOL)isMessagedHomepodSettingsEnabledForClientController:(id)c { return YES; }
- (BOOL)isCurrentDeviceResidentCapableForRemoteEventRouterClientController:(id)c { return YES; }
- (id)primaryResidentClientWithMessageTargetUUID:(id)a queue:(id)q dataSource:(id)d messageDispatcher:(id)m notificationCenter:(id)n requestMessageName:(id)r updateMessageName:(id)u multiHopFetchResponseMessageName:(id)f storeReadHandle:(id)s storeWriteHandle:(id)w {
    return [HKRouterStub new];
}
- (id)residentClientWithAccessoryUUID:(id)a homeUUID:(id)h queue:(id)q dataSource:(id)d messageDispatcher:(id)m notificationCenter:(id)n requestMessageName:(id)r updateMessageName:(id)u multiHopFetchResponseMessageName:(id)f storeReadHandle:(id)s storeWriteHandle:(id)w {
    gRouterClientsMade++;
    return [HKRouterStub new];
}
// Everything else Apple asks of a collaborator answers nil / NO.
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel {
    return [super methodSignatureForSelector:sel] ?: [NSMethodSignature signatureWithObjCTypes:"@@:@@@@"];
}
- (void)forwardInvocation:(NSInvocation *)inv {
    if (inv.methodSignature.methodReturnLength) {
        id none = nil;
        [inv setReturnValue:&none];
    }
}
@end

static int router_clients_for_accessory(id controller, dispatch_queue_t queue, BOOL isSelf) {
    gRouterClientsMade = 0;
    gRouterDeviceIsSelf = isSelf;
    ((void (*)(id, SEL, id))objc_msgSend)(controller, sel_registerName("createResidentRouterForAccessoryUUID:"), [NSUUID UUID]);
    dispatch_sync(queue, ^{});
    return gRouterClientsMade;
}

static void check_self_event_router(BOOL expectInjected) {
    Class ctlCls = objc_getClass("HMDHomeRemoteEventRouterClientController");
    SEL initSel = sel_registerName("initWithMessageTargetUUID:workQueue:dataSource:routerClientFactory:requestMessageName:updateMessageName:multiHopFetchResponseMessageName:clientUserMessagePolicy:currentAccessoryUUID:assertionController:remoteTransportStartFuture:delegatingRouterFactory:");
    if (!ctlCls || !class_getInstanceMethod(ctlCls, initSel)) {
        printf("SKIP: HMDHomeRemoteEventRouterClientController not present on this OS\n");
        return;
    }
    static HKRouterStub *stub;
    stub = [HKRouterStub new];
    dispatch_queue_t queue = dispatch_queue_create("router-test", DISPATCH_QUEUE_SERIAL);
    id future = call_id(objc_getClass("HMFFuture"), "futureWithNoValue");
    id (^noRouter)(void) = ^id(void) { return nil; };
    id controller = ((id (*)(id, SEL, id, id, id, id, id, id, id, id, id, id, id, id))objc_msgSend)(
        call_id(ctlCls, "alloc"), initSel, [NSUUID UUID], queue, stub, stub, @"req", @"upd", @"fetch",
        stub, nil, stub, future, noRouter);

    check_long("router.otherAccessoryGetsClient", router_clients_for_accessory(controller, queue, NO), 1);
    check_long("router.ownAccessoryGetsClient", router_clients_for_accessory(controller, queue, YES), expectInjected ? 0 : 1);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        BOOL loadViaBundle = NO;
        BOOL forceBaseline = NO;
        for (int i = 1; i < argc; i++) {
            if (strcmp(argv[i], "--load-via-bundle") == 0) {
                loadViaBundle = YES;
            } else if (strcmp(argv[i], "--expect-baseline") == 0) {
                forceBaseline = YES;
            }
        }

        const char *testMode = getenv("HOMEROOST_TEST_MODE");
        const char *disableEnv = getenv("HOMEROOST_DISABLE");
        const char *disableMatterEnv = getenv("HOMEROOST_DISABLE_MATTER");

        BOOL isDisabled = (disableEnv && strcmp(disableEnv, "1") == 0);
        BOOL isMatterDisabled = (disableMatterEnv && strcmp(disableMatterEnv, "1") == 0);
        BOOL expectInjected = (!forceBaseline && !isDisabled && testMode && strcmp(testMode, "1") == 0);

        printf("=== homeroost macOS shim test (expect=%s, loader=%s, disable=%d, disableMatter=%d) ===\n",
               expectInjected ? "INJECTED" : "BASELINE",
               loadViaBundle ? "NSBundle" : "dlopen",
               isDisabled,
               isMatterDisabled);

        // Edge case 4: exercise either dlopen() or NSBundle load path
        if (loadViaBundle) {
            NSBundle *hmfBundle = [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/HMFoundation.framework"];
            NSBundle *hkdBundle = [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/HomeKitDaemon.framework"];
            if (![hmfBundle load] || ![hkdBundle load]) {
                fprintf(stderr, "FAIL: NSBundle load failed\n");
                return 2;
            }
        } else {
            void *h1 = dlopen("/System/Library/PrivateFrameworks/HMFoundation.framework/HMFoundation", RTLD_NOW);
            void *h2 = dlopen("/System/Library/PrivateFrameworks/HomeKitDaemon.framework/HomeKitDaemon", RTLD_NOW);
            if (!h1 || !h2) {
                fprintf(stderr, "FAIL: dlopen failed: %s\n", dlerror());
                return 2;
            }
        }

        Class capsCls = objc_getClass("HMDDeviceCapabilities");
        if (!capsCls) {
            fprintf(stderr, "FAIL: HMDDeviceCapabilities not found\n");
            return 2;
        }

        // Edge case 5a: concurrent multi-threaded singleton access & idempotency
        void *ptrs[8] = {0};
        BOOL capsRes[8] = {0};
        void **ptrsPtr = ptrs;
        BOOL *capsResPtr = capsRes;
        dispatch_apply(8, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t idx) {
            id c = call_id(capsCls, "deviceCapabilities");
            ptrsPtr[idx] = (__bridge void *)c;
            capsResPtr[idx] = call_bool(c, "isResidentCapable");
        });
        BOOL allSamePtr = (ptrs[0] != NULL);
        BOOL allSameRes = YES;
        for (size_t i = 0; i < 8; i++) {
            if (ptrs[i] != ptrs[0]) allSamePtr = NO;
            if (capsRes[i] != expectInjected) allSameRes = NO;
        }
        check_bool("concurrent.deviceCapabilities.sameSingletonPtr", allSamePtr, YES);
        check_bool("concurrent.deviceCapabilities.consistentResult", allSameRes, YES);

        id localCaps = call_id(capsCls, "deviceCapabilities");
        if (!localCaps) {
            fprintf(stderr, "FAIL: +[HMDDeviceCapabilities deviceCapabilities] returned nil\n");
            return 2;
        }

        // Core local HMDDeviceCapabilities checks
        check_bool("local.isResidentCapable", call_bool(localCaps, "isResidentCapable"), expectInjected);
        check_bool("local.isRemoteGatewayCapable", call_bool(localCaps, "isRemoteGatewayCapable"), expectInjected);
        check_cap(localCaps, "supportsHomeHub", expectInjected);
        check_cap(localCaps, "supportsResidentSelection", expectInjected);
        check_cap(localCaps, "supportsResidentActionSetStateEvaluation", expectInjected);
        check_cap(localCaps, "supportsResidentFirstAccessoryCommunication", expectInjected);
        check_cap(localCaps, "supportsResidentFirmwareUpdate", expectInjected);
        check_cap(localCaps, "supportsEventLog", expectInjected);
        check_cap(localCaps, "supportsWakeOnLAN", expectInjected);

        // Edge case 2: Matter opt-out gate (HOMEROOST_DISABLE_MATTER=1)
        BOOL expectMatter = expectInjected && !isMatterDisabled;
        check_cap(localCaps, "supportsNativeMatter", expectMatter);

        // Verify backing _objectModel (used for CloudKit/IDS serialization)
        Ivar modelIvar = class_getInstanceVariable([localCaps class], "_objectModel");
        id model = modelIvar ? object_getIvar(localCaps, modelIvar) : nil;
        if (!model) {
            fprintf(stderr, "FAIL: _objectModel ivar nil\n");
            gFailures++;
        } else {
            NSNumber *resNum = [model valueForKey:@"residentCapable"];
            NSNumber *gwNum = [model valueForKey:@"remoteGatewayCapable"];
            check_bool("local._objectModel.residentCapable", [resNum boolValue], expectInjected);
            check_bool("local._objectModel.remoteGatewayCapable", [gwNum boolValue], expectInjected);
        }

        // Edge case 3: HMFProductInfo must NOT be globally spoofed outside createCurrentResidentCapabilities
        Class pinfoCls = objc_getClass("HMFProductInfo");
        id curPinfo = call_id(pinfoCls, "productInfo");
        check_long("HMFProductInfo.productPlatform (must stay macOS=1)", call_long(curPinfo, "productPlatform"), 1);
        if (is_macos14()) {
            // macOS 14 reports 9 on some Macs; it only must not be AppleTV (4).
            check_bool("HMFProductInfo.productClass not spoofed to AppleTV", call_long(curPinfo, "productClass") != 4, YES);
        } else {
            check_long("HMFProductInfo.productClass (must stay Mac=8)", call_long(curPinfo, "productClass"), 8);
        }

        // Edge case 5b: Remote device isolation (Mac=NO, iPhone=NO, real AppleTV=YES)
        id ver = call_id(curPinfo, "softwareVersion");
        struct {
            const char *name;
            NSInteger platform;
            NSInteger pclass;
            BOOL expectRes;
            BOOL expectGw;
        } remoteCases[] = {
            {"remoteMac", 1, 8, NO, NO},
            {"remoteiPhone", 2, 1, NO, NO},
            {"remoteAppleTV", 4, 4, YES, YES},
        };
        for (size_t i = 0; i < sizeof(remoteCases) / sizeof(remoteCases[0]); i++) {
            id rp = ((id (*)(id, SEL, NSInteger, NSInteger, id))objc_msgSend)(
                call_id(pinfoCls, "alloc"),
                sel_registerName("initWithPlatform:class:softwareVersion:"),
                remoteCases[i].platform, remoteCases[i].pclass, ver);
            id rc = ((id (*)(id, SEL, id))objc_msgSend)(
                call_id(capsCls, "alloc"),
                sel_registerName("initWithProductInfo:"),
                rp);
            char lbl1[128], lbl2[128];
            snprintf(lbl1, sizeof(lbl1), "%s.isResidentCapable", remoteCases[i].name);
            snprintf(lbl2, sizeof(lbl2), "%s.isRemoteGatewayCapable", remoteCases[i].name);
            check_bool(lbl1, call_bool(rc, "isResidentCapable"), remoteCases[i].expectRes);
            check_bool(lbl2, call_bool(rc, "isRemoteGatewayCapable"), remoteCases[i].expectGw);
        }

        // Verify HH2 data sources
        const char *dsNames[] = {
            "HMDHomeLocalDeviceCapabilitiesDataSource",
            "HMDDefaultResidentDeviceManagerRoarV3DataSource",
            "HMDDefaultResidentDeviceManagerRoarDataSource",
        };
        for (size_t i = 0; i < sizeof(dsNames) / sizeof(dsNames[0]); i++) {
            Class dsCls = objc_getClass(dsNames[i]);
            if (dsCls) {
                id ds = call_id(call_id(dsCls, "alloc"), "init");
                check_bool(dsNames[i], call_bool(ds, "isResidentCapable"), expectInjected);
            } else {
                printf("SKIP: %s not present on this OS\n", dsNames[i]);
            }
        }

        // Edge case 7: dladdr() verification that HomeManager / RoarV3 / Home hooks are bound cleanly
        check_hook_binding("HMDHomeManager", "residentEnabledState", expectInjected);
        check_hook_binding("HMDHomeManager", "isResidentEnabled", expectInjected);
        check_hook_binding("HMDHomeManager", "createCurrentResidentCapabilities", expectInjected);
        check_hook_binding("HMDDefaultResidentDeviceManagerRoarBackingStore", "findResidents:outHasResidents:", expectInjected);
        check_hook_binding("HMDHome", "setHomeHubState:", expectInjected);
        check_hook_binding("HMDResidentDeviceManagerRoarV3", "_startActingAsResident", expectInjected);
        check_hook_binding("HMDResidentStatusChannel", "domainDataPairsPayload", expectInjected);

        // Edge case 8: optional HMDHomeKitVersion override (HOMEROOST_HK_VERSION)
        Class hkVerCls = objc_getClass("HMDHomeKitVersion");
        if (hkVerCls) {
            id curVer = call_id(hkVerCls, "currentVersion");
            id verStr = curVer ? call_id(curVer, "versionString") : nil;
            const char *hkVerEnv = getenv("HOMEROOST_HK_VERSION");
            if (expectInjected && hkVerEnv && hkVerEnv[0] != '\0') {
                NSString *expected = [NSString stringWithUTF8String:hkVerEnv];
                check_bool("HMDHomeKitVersion.currentVersion matches HOMEROOST_HK_VERSION",
                           [verStr isEqualToString:expected], YES);
            } else {
                check_bool("HMDHomeKitVersion.currentVersion non-empty stock",
                           ([verStr isKindOfClass:[NSString class]] && [(NSString *)verStr length] > 0), YES);
            }
        }

        check_lone_election(expectInjected);
        check_self_event_router(expectInjected);

        if (gFailures > 0) {
            fprintf(stderr, "FAILED: %d assertion(s) failed\n", gFailures);
            return 1;
        }
        printf("ALL PASSED (%s, loader=%s)\n",
               expectInjected ? "INJECTED" : "BASELINE",
               loadViaBundle ? "NSBundle" : "dlopen");
        return 0;
    }
}
