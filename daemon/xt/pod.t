#!perl
# $Id: xt/pod.t 2025-11-29 05:29:25 -0600 rapidcow $
#
# xt/pod.t - POD syntax check
# (from module-starter)

use 5.006;
use strict;
use warnings;
use Test::More;

# Ensure a recent version of Test::Pod
my $min_tp = 1.22;
eval "use Test::Pod $min_tp";
plan skip_all => "Test::Pod $min_tp required for testing POD" if $@;

all_pod_files_ok();
