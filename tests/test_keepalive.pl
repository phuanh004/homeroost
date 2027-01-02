#!/usr/bin/perl
use strict;
use warnings;
use Test::More;
use FindBin;
use IO::Socket::INET;
use Socket qw(AF_UNIX SOCK_STREAM PF_UNSPEC);
require "$FindBin::Bin/../scripts/apns-relay.pl";

sub target {
    my ($state) = @_;
    open my $fh, '<', \$state or die $!;
    return scalar find_target($fh, '192.0.2.2:49161');
}

my $state = "ALL tcp 127.0.0.1:15223 <- 17.0.0.1:5223 <- 192.0.2.2:49161 ESTABLISHED:ESTABLISHED\n";
is target($state), '17.0.0.1', 'original Apple endpoint';
ok !defined target($state . $state), 'ambiguous state rejected';
ok !defined target(''), 'missing redirect rejected';
ok !defined target("ALL tcp 127.0.0.1:15223 <- 192.0.2.2:49161 ESTABLISHED:ESTABLISHED\n"),
    'direct connect to listener rejected';
for my $change (
    ['17.0.0.1', '192.0.2.3'],
    ['127.0.0.1', '127.0.0.2'],
    [':5223', ':443'],
    [':49161', ':49162'],
    ['ESTABLISHED', 'FIN_WAIT_2'],
) {
    my ($old, $new) = @$change;
    (my $other = $state) =~ s/\Q$old\E/$new/;
    ok !defined target($other), "reject $new";
    is target($other . $state), '17.0.0.1', 'ignore unrelated states in the same snapshot';
}

if ($^O eq 'darwin') {
    my $s = IO::Socket::INET->new(LocalAddr => '127.0.0.1', Listen => 1, Proto => 'tcp') or die $!;
    for my $seconds (30, 45, 60) {
        configure($s, $seconds);
        pass "socket settings verified at $seconds seconds";
    }
}

alarm 15;
socketpair(my $a, my $b, AF_UNIX, SOCK_STREAM, PF_UNSPEC) or die $!;
socketpair(my $c, my $d, AF_UNIX, SOCK_STREAM, PF_UNSPEC) or die $!;
my $pid = fork();
die $! unless defined $pid;
if (!$pid) {
    close $a;
    close $d;
    pump($b, $c);
    POSIX::_exit(0);
}
close $b;
close $c;
my $message = pack('C*', 0..255) x 256;
my $sender = fork();
die $! unless defined $sender;
if (!$sender) {
    close $d;
    print $a $message or die $!;
    $a->flush;
    shutdown($a, 1);
    POSIX::_exit(0);
}
local $/;
my $received = <$d>;
waitpid $sender, 0;
is $?, 0, 'sender completed';
ok $received eq $message, 'preserve binary traffic across buffers';
print $d "reply" or die $!;
$d->flush;
shutdown($d, 1);
is scalar(<$a>), 'reply', 'drain reverse traffic';
waitpid $pid, 0;
is $?, 0, 'relay exited cleanly';

{
    socketpair(my $left, my $right, AF_UNIX, SOCK_STREAM, PF_UNSPEC) or die $!;
    ok !client_closed($left), 'open quiet socket is not closed';
    syswrite($right, 'x') or die $!;
    ok !client_closed($left), 'open socket with unread data is not closed';
    is sysread($left, my $buf, 1), 1, 'client_closed peek does not consume unread data';
    is $buf, 'x', 'unread byte preserved after peek';
    close $right;
    ok client_closed($left), 'peer-closed socket detected as closed';
    close $left;
}

if ($^O eq 'darwin') {
    my $script = "$FindBin::Bin/../scripts/keepalive.sh";
    is system('/bin/bash', '-n', $script), 0, 'keepalive.sh syntax valid';
    my $out = `/bin/bash "$script" status 2>&1`;
    is $?, 0, 'keepalive.sh status exits cleanly';
    like $out, qr/^APNs keepalive (?:ready \| idle \d+s \| active connections \d+|paused by kill switch\. Stop to remove\.|inactive or starting\. Stop to clean up\.|off)\n\z/,
        'keepalive.sh status format valid';
    if ($> != 0) {
        for my $cmd (qw(start restart stop)) {
            my $err = `/bin/bash "$script" $cmd 2>&1`;
            isnt $?, 0, "keepalive.sh $cmd requires root";
            like $err, qr/Use sudo/, "keepalive.sh $cmd reports sudo requirement";
        }
    }
}
done_testing;
