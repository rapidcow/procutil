# named for CPAN Proc::Daemon
#
# (eh like, i don't want to use it?  I prefer
# to have my own pre-fork code :/)

package RdKw::Proc::Daemon;
# $Id: Daemon.pm 2026-12-28 11:32:23 -0600 rapidcow $

use strict;
use warnings;

use Exporter;
our @ISA = qw( Exporter );
our @EXPORT_OK = qw( daemon pidfile ready suicide voidstd );

use Config ();
use Encode ();
use Fcntl ();
use File::Spec;
use IO::Select;
use RdKw::I18N::CodeSets;
use POSIX ();

use constant BUFSIZ => 4096;

sub voidstd
{
	my $me = 'voidstd';
	my $cs = RdKw::I18N::CodeSets->locale;
	open my $void, '+<', File::Spec->devnull
		or die $cs->tagmsg($me => $cs->diag('open(/dev/null): %m'));
	open STDIN, '<&', $void
		or die $cs->tagmsg($me => $cs->diag('dup(/dev/null, STDIN): %m'));
	# Suppress meaningless "Wide character in %s" warnings;
	# these are void streams anyways, be it bytes or runes.
	open STDOUT, '>&:utf8', $void
		or die $cs->tagmsg($me => $cs->diag('dup(/dev/null, STDOUT): %m'));
	open STDERR, '>&:utf8', $void
		or die $cs->tagmsg($me => $cs->diag('dup(/dev/null, STDERR): %m'));
}

sub suicide
{
	my $status = @_ ? shift : $?;

	# system() sets $? to -1 on exec failure.
	# In that case we should not try to look for
	# a signal, and just die.
	if ($status > 0 && ( my $sig = $status & 127 )) {
		my @names = split ' ', $Config::Config{sig_name};
		my @nums  = split ' ', $Config::Config{sig_num};
		my %names;  @names{@nums} = @names;

		unless ($sig == POSIX::SIGKILL() ||
		        $sig == POSIX::SIGSTOP())
		{
			$SIG{$names{$sig}} = 'DEFAULT';
		}

		POSIX::sigprocmask(
			POSIX::SIG_UNBLOCK(),
			POSIX::SigSet->new($sig),
		);

		POSIX::raise($sig);

		# Fallback, should raise() fail or return.
		exit(128 + $sig);
	}

	exit($status >> 8);
}

sub daemon (&)
{
	my $me = 'daemon';
	my $cs = RdKw::I18N::CodeSets->locale;
	my ($code) = @_;

	pipe my $ready, READY or die $cs->tagmsg($me, $cs->diag('pipe READY: %m'));
	pipe my $error, ERROR or die $cs->tagmsg($me, $cs->diag('pipe ERROR: %m'));

	# text stream!
	binmode(READY, ':encoding(UTF-8)');
	binmode(ERROR, ':encoding(UTF-8)');

	# autoflush
	select( (select(READY), $|++)[0] );
	select( (select(ERROR), $|++)[0] );

	my $kid = fork;
	defined $kid or die $cs->tagmsg($me => $cs->diag('fork: %m'));
	if ($kid == 0) {
		goto CHLD;
	}

	close READY;
	close ERROR;

	# credit to GPT for the IO::Select code :]
	#
	# deadlock *may* happen if we block on READY, but
	# ERROR is emitted before closing READY? :/  dunno.
	#  I think this is a bit paranoid, but we'll see.
	my $sel = IO::Select->new($ready, $error);
	my %buf = map { $_ => '' } $ready, $error;
	my $failed = 0;

	while ($sel->count) {
		for my $fh ($sel->can_read) {
			my $n = sysread($fh, $buf{$fh}, BUFSIZ(),
				length $buf{$fh});
			defined $n or die $cs->tagmsg($me => $cs->diag(
				'sysread(%s): %m',
				$fh == $ready ? 'READY' : 'ERROR'));

			if ($n == 0) {
				$sel->remove($fh);
				close $fh;
				next;
			}

			print STDERR Encode::decode(
				'UTF-8', $buf{$fh},
				(Encode::FB_CROAK() |
					Encode::STOP_AT_PARTIAL()) &
				~Encode::LEAVE_SRC(),
			);

			$failed = 1 if $fh == $error;
		}
	}

	if ($failed) {
		waitpid $kid, 0;
		return undef;
	} else {
		return $kid;
	}

CHLD:
	close $ready;
	close $error;

	my $ok = eval {
		POSIX::setsid() != -1
			or die $cs->tagmsg($me => $cs->diag('setsid: %m'));

		local $SIG{__WARN__} = sub {
			print READY @_;
		};
		$code->();
		1;
	};

	unless ($ok) {
		if (defined fileno(ERROR)) {
			# error before ready()
			local $!;
			print ERROR $@;
			close ERROR;
			close READY;
		} else {
			# error after ready()
			die $@;
		}
	}

	exit $! if $!;
	@_ = ($ok ? 0 : $? || 255 << 8);
	goto &suicide;
}

sub ready
{
	close READY;
	close ERROR;
	delete $SIG{__WARN__};
}

# pidfile!
#
# flock magic by Anthropic Claude (web)
sub pidfile
{
	my $me = 'pidfile';
	my $cs = RdKw::I18N::CodeSets->locale;
	my ($file) = @_;

	# Do not use '>', or we would wipe the running
	# daemon's pid before we obtain the lock.
	open my $fh, '+>>', $cs->to_fs($file)
		or die $cs->tagmsg($me => $cs->diag('open(%Q): %m', $file));

	unless (flock $fh, Fcntl::LOCK_EX() | Fcntl::LOCK_NB()) {
		die $cs->tagmsg($me => $cs->diag('flock(%Q): %m', $file))
			unless $!{EWOULDBLOCK};
		seek $fh, 0, 0;
		my $pid = <$fh>;
		defined $pid ? chomp $pid : ($pid = '?');
		die $cs->tagmsg($me => "already running (pid $pid)");
	}

	truncate $fh, 0
		and print $fh "$$\n"
		and $fh->flush
		or die $cs->tagmsg($me => $cs->diag('write(%Q): %m', $file));

	$fh;
}

1;
