#!/usr/bin/env perl

# Tests for report-tree-drift: Claude Code UserPromptSubmit/SessionStart hook
#
# Run:  prove -v ~/common/conf/ai/t/report-tree-drift.t
#
# Each test builds a throwaway git repo, feeds the hook a JSON payload on
# stdin, and inspects the additionalContext it injects (or checks that it
# stayed silent).  Every run gets its own XDG_CACHE_HOME so the snapshots
# under test never touch the real cache and tests cannot leak into each other.

use 5.14.0;
use warnings;
use autodie;

use Test::More;
use JSON::MaybeXS qw(decode_json encode_json);
use File::Basename qw(dirname);
use Cwd qw(getcwd);
use Path::Class::Tiny;                          # also where tempdir() comes from: see new_repo

my $HOOK = path(dirname(__FILE__))->parent->child('devtools', 'report-tree-drift')->absolute;
ok -x $HOOK, "hook script exists and is executable";


# ============================================================
#  Helpers
# ============================================================

# A fresh repo plus a fresh snapshot cache, so each test starts from nothing.
#
# The tempdir() here is Path::Class::Tiny's, NOT File::Temp's: it exports one
# too, and whichever is imported last wins.  Theirs returns an object that
# deletes the whole tree when it goes out of scope, so the object has to be
# kept alive or the repo evaporates the moment this sub returns.  Stashing it
# as `guard` ties the tree's lifetime to the test using it, which is what we
# want anyway: cleanup per test rather than all at once at exit.
sub new_repo
{
	my $root  = tempdir();
	my $repo  = "$root/repo";
	my $cache = "$root/cache";

	mkdir $repo;
	mkdir $cache;

	my $prev = getcwd();
	chdir $repo;
	run_quiet('git', 'init', '-q', '-b', 'master', '.');
	run_quiet('git', 'config', 'user.email', 'test@example.com');
	run_quiet('git', 'config', 'user.name',  'Test');
	chdir $prev;

	return { guard => $root, repo => $repo, cache => $cache };
}

sub run_quiet
{
	my (@cmd) = @_;

	open my $devnull, '>', '/dev/null';
	open my $keep_out, '>&', \*STDOUT;
	open STDOUT, '>&', $devnull;
	my $rc = system(@cmd);
	open STDOUT, '>&', $keep_out;

	return $rc;
}

# Run a git command inside the test repo.
sub in_repo
{
	my ($ctx, @cmd) = @_;

	my $prev = getcwd();
	chdir $ctx->{repo};
	my $rc = run_quiet(@cmd);
	chdir $prev;

	return $rc;
}

sub write_file
{
	my ($ctx, $name, $content) = @_;

	open my $fh, '>', "$ctx->{repo}/$name";
	print $fh $content;
	close $fh;

	return;
}

# Feed the hook a payload and return the injected context, or undef if the hook
# stayed silent.  Dies if the hook exits non-zero: it is advisory and must
# always exit 0.
sub run_hook
{
	my ($ctx, %opt) = @_;

	my $payload = encode_json({
		hook_event_name => $opt{event} // 'UserPromptSubmit',
		session_id      => $opt{session} // 'test-session',
		cwd             => $opt{cwd} // $ctx->{repo},
		( exists $opt{source} ? ( source => $opt{source} ) : () ),
	});
	$payload = $opt{raw} if exists $opt{raw};

	my $in = "$ctx->{cache}/payload.json";
	open my $fh, '>', $in;
	print $fh $payload;
	close $fh;

	local $ENV{XDG_CACHE_HOME} = $ctx->{cache};
	my $out = qx{ perl \Q$HOOK\E < \Q$in\E 2>/dev/null };
	my $exit = $? >> 8;

	is $exit, 0, "hook exited 0 ($opt{label})" if $opt{label};

	return undef unless defined $out && length $out;

	my $decoded = eval { decode_json($out) };
	return undef unless $decoded;

	return $decoded->{hookSpecificOutput}{additionalContext};
}

# Establish a baseline snapshot, so the next call reports a delta.
sub baseline
{
	my ($ctx, %opt) = @_;
	run_hook($ctx, %opt);
	return;
}


# ============================================================
#  Silence when there is nothing to say
# ============================================================

subtest 'silent with no baseline and no change' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');

	is run_hook($ctx, label => 'first turn'), undef,
		'first turn in a repo says nothing (no baseline to diff)';
	is run_hook($ctx, label => 'second turn'), undef,
		'unchanged tree says nothing (costs no context)';
};

subtest 'silent outside a git repo' => sub
{
	my $ctx = new_repo();
	is run_hook($ctx, cwd => '/tmp', label => 'non-repo cwd'), undef,
		'a cwd outside any git repo says nothing';
};

subtest 'fails open on junk input' => sub
{
	my $ctx = new_repo();
	is run_hook($ctx, raw => 'not json at all', label => 'malformed'), undef,
		'unparseable stdin says nothing and still exits 0';
	is run_hook($ctx, raw => '{}', label => 'empty object'), undef,
		'payload missing every field says nothing';
};

subtest 'untracked files are ignored' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');
	baseline($ctx);

	write_file($ctx, 'scratch.log', "noise\n");
	is run_hook($ctx, label => 'untracked'), undef,
		'a new untracked file is not reported (status runs with -uno)';
};


# ============================================================
#  Reporting real movement
# ============================================================

subtest 'reports a newly modified tracked file' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');
	baseline($ctx);

	write_file($ctx, 'a.txt', "one\ntwo\n");
	my $note = run_hook($ctx, label => 'dirty file');

	ok defined $note, 'a modified tracked file produces a briefing';
	like $note, qr/newly modified/,      'names it as newly modified';
	like $note, qr/\ba\.txt\b/,          'names the file';
	like $note, qr/did not do this/,     'tells the agent it was not the author';
};

subtest 'reports a branch switch' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');
	baseline($ctx);

	in_repo($ctx, 'git', 'checkout', '-qb', 'feature');
	my $note = run_hook($ctx, label => 'branch switch');

	ok defined $note, 'a branch switch produces a briefing';
	like $note, qr/branch: master -> feature/, 'names both branches';
};

subtest 'reports a stash appearing' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');
	write_file($ctx, 'a.txt', "one\ntwo\n");
	baseline($ctx);

	in_repo($ctx, 'git', 'stash', '-q');
	my $note = run_hook($ctx, label => 'stash');

	ok defined $note, 'a stash produces a briefing';
	like $note, qr/stash: 0 -> 1 entry/, 'reports the stash count change';
	like $note, qr/no longer modified/,  'reports that the dirty file went clean';
};

subtest 'reports a HEAD move with commit count and changed files' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	write_file($ctx, 'b.txt', "one\n");
	in_repo($ctx, 'git', 'add', '.');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');
	baseline($ctx);

	for my $i (1 .. 3)
	{
		write_file($ctx, 'a.txt', "one\nline $i\n");
		in_repo($ctx, 'git', 'commit', '-qam', "change $i");
	}
	my $note = run_hook($ctx, label => 'head move');

	ok defined $note, 'a HEAD move produces a briefing';
	like $note, qr/HEAD: \w+ -> \w+/,       'reports both shas';
	like $note, qr/3 new commits/,          'counts the new commits';
	like $note, qr/files changed by that move/, 'lists what the move touched';
	like $note, qr/\ba\.txt\b/,             'names the changed file';
	unlike $note, qr/\bb\.txt\b/,           'does not name an untouched file';
};


# ============================================================
#  SessionStart gating
# ============================================================

subtest 'SessionStart only speaks up on resume' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');
	baseline($ctx);

	write_file($ctx, 'a.txt', "one\ntwo\n");

	is run_hook($ctx, event => 'SessionStart', source => 'startup', label => 'startup'),
		undef, 'a fresh startup says nothing';
	is run_hook($ctx, event => 'SessionStart', source => 'clear', label => 'clear'),
		undef, 'a cleared session says nothing (its memory of the tree is gone)';

	my $note = run_hook($ctx, event => 'SessionStart', source => 'resume', label => 'resume');
	ok defined $note, 'a resume gets the briefing';
	like $note, qr/newly modified/, 'and it describes the change';
};


# ============================================================
#  The Syncthing hazard: ref arrived, objects did not
# ============================================================

subtest 'detects a ref naming an absent object' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');
	baseline($ctx);

	# Exactly the Syncthing failure: the tiny refs/heads file has arrived
	# naming a commit whose loose object has not.  Written by hand rather than
	# by deleting objects, so the test never runs a destructive git command.
	write_file($ctx, '.git/refs/heads/master',
		"00000000000000000000000000000000000000ab\n");

	my $note = run_hook($ctx, label => 'absent object');

	ok defined $note, 'an unresolvable HEAD produces a briefing';
	like $note, qr/NOT present in this repository/, 'says the object is missing';
	like $note, qr/NOT corruption/,                 'says it is not corruption';
	like $note, qr/Syncthing/,                      'names the actual cause';
	like $note, qr/Do NOT run/,                     'warns against the wrong fix';
	like $note, qr/git gc/,                         'names gc specifically';
	like $note, qr/syncthing-rescan/,               'points at the real recovery';
};

subtest 'an unborn branch is not mistaken for a missing object' => sub
{
	my $ctx = new_repo();

	# Baseline while the repo has no commits at all, then make the first one.
	baseline($ctx);
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'first');

	my $note = run_hook($ctx, label => 'unborn to first commit');

	ok defined $note, 'the first commit registers as a HEAD move';
	unlike $note, qr/NOT present in this repository/,
		'a repo with no commits yet is never reported as a missing object';

	# Not /Syncthing/: the standard preamble names it as one of the possible
	# authors of any change, so only the warning's own wording distinguishes it.
	unlike $note, qr/Do NOT run/, 'and raises no gc warning';
};


# ============================================================
#  Snapshots are per (session, repo)
# ============================================================

subtest 'snapshots do not bleed between sessions or repos' => sub
{
	my $ctx = new_repo();
	write_file($ctx, 'a.txt', "one\n");
	in_repo($ctx, 'git', 'add', 'a.txt');
	in_repo($ctx, 'git', 'commit', '-qm', 'base');

	baseline($ctx, session => 'session-a');
	write_file($ctx, 'a.txt', "one\ntwo\n");

	ok defined run_hook($ctx, session => 'session-a', label => 'session a'),
		'the session that has a baseline sees the delta';
	is run_hook($ctx, session => 'session-b', label => 'session b'), undef,
		'a different session has no baseline and stays silent';
};

done_testing();
