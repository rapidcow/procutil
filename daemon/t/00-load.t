#!perl
#
# t/00-load.t - basic load

use 5.008;
use strict;
use warnings;
use Test::More tests => 1;

BEGIN {
	my @module = qw(
		RdKw::Proc::Daemon
	);
	foreach my $module (@module) {
		use_ok( $module ) or BAIL_OUT;
	}
}
diag( "Testing RdKw::Proc::Daemon ???, Perl $], $^X" );
