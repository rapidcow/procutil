#!perl
# $Id: xt/changes.t 2026-02-16 04:01:51 -0600 rapidcow $
#
# xt/changes.t - change log format check
# (from module-starter)

use 5.006;
use strict;
use warnings;
use Test::More;

eval "use Test::CPAN::Changes";
plan skip_all => "Test::CPAN::Changes required" if $@;

changes_ok();
