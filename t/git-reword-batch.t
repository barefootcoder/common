#!/usr/bin/env perl

# Run:  prove -v ~/common/t/git-reword-batch.t
#
# The test that matters most is `all commits survive`.  The rewrite works by handing `git rebase`
# a wholesale replacement todo list, and a todo that names only the commits being reworded silently
# DROPS every commit after them.  That bug existed, and would have destroyed every commit above
# the edited range.

use 5.14.0;
use warnings;
use autodie ':all';

use Test::More;
use File::Temp			qw< tempdir >;
use File::Basename		qw< dirname >;
use Cwd					qw< abs_path >;

my $REPO_ROOT = abs_path(dirname(abs_path($0)) . '/..');
my $SCRIPT    = "$REPO_ROOT/bin/git-reword-batch";
$ENV{PATH}    = "$REPO_ROOT/bin:$ENV{PATH}";

plan skip_all => "can't find $SCRIPT" unless -x $SCRIPT;


my $repo = build_repo(5);

# ----------------------------------------------------------------------------- propose

my $msgfile = "$repo/../msgs.txt";
run("$SCRIPT -r $repo -p -c 3 -o $msgfile");
ok -e $msgfile, "propose wrote a proposal file";

my $proposal = slurp($msgfile);
like $proposal, qr/3 of 5 unpushed commits/, "proposal reports the right denominator";

my ($first) = $proposal =~ /^(commit number \d)/m;
is $first, 'commit number 1', "proposal leads with the OLDEST commit";
unlike $proposal, qr/commit number 4/, "proposal excludes commits outside the range";


# ----------------------------------------------------------------------------- apply

# dirty the worktree: a message-only rewrite must not disturb it
spew("$repo/f5", "5\nWIP\n");
spew("$repo/scratch.tmp", "untracked\n");
my $status_before = git($repo, 'status --porcelain');
my $mtime_before  = (stat "$repo/f5")[9];

my $edited = $proposal;
$edited =~ s/^commit number 2\n\nThis body is far too verbose\.$/trimmed second/m
		or die("test bug: could not edit the proposal");
spew($msgfile, $edited);

run("$SCRIPT -r $repo -a $msgfile");

is git($repo, 'rev-list --count HEAD'), 5, "all commits survive (none dropped outside the range)";

my @subjects = split /\n/, git($repo, "log --reverse --format=%s");
is $subjects[1], 'trimmed second', "the edited message was applied";
is $subjects[0], 'commit number 1', "an untouched message in range is left alone";
is $subjects[3], 'commit number 4', "a commit above the range keeps its message";
is $subjects[4], 'commit number 5', "the tip keeps its message";

is git($repo, 'status --porcelain'), $status_before, "working tree is untouched";
is +(stat "$repo/f5")[9], $mtime_before, "modified file keeps its mtime";


# ----------------------------------------------------------------------------- rollback

run("$SCRIPT -r $repo -R");
is git($repo, 'rev-list --count HEAD'), 5, "rollback keeps the commit count";
my @after = split /\n/, git($repo, "log --reverse --format=%s");
is $after[1], 'commit number 2', "rollback restored the original message";


# ----------------------------------------------------------------------------- refusals

my $out = run_fails("$SCRIPT -r $repo -p");
like $out, qr/-p requires -c/, "propose without a count is refused";

$out = run_fails("$SCRIPT -r /nonexistent-repo-xyz -s");
like $out, qr/not a directory/, "a bogus repo path is refused";

my $unmapped = build_repo(2, 'git@github.com:someone/not-in-the-map.git');
$out = run_fails("$SCRIPT -r $unmapped -s");
like $out, qr/no section for/, "a repo missing from git-peers.conf is refused";

done_testing;


######################################################################

sub build_repo
{
	my ($commits, $origin) = @_;
	$origin //= 'git@github.com:barefootcoder/common.git';
	my $dir = tempdir("git-reword-t-XXXXXX", TMPDIR => 1, CLEANUP => 1);
	my $r = "$dir/repo";
	qx{git init -q "$r" 2>&1};
	git($r, 'config user.email t@t');
	git($r, 'config user.name tester');
	git($r, qq{remote add origin "$origin"});
	foreach my $n (1 .. $commits)
	{
		spew("$r/f$n", "$n\n");
		git($r, "add f$n");
		git($r, qq{commit -q -m "commit number $n\n\nThis body is far too verbose."});
	}
	return $r;
}

sub git
{
	my ($dir, $cmd) = @_;
	my $out = qx{git -C "$dir" $cmd 2>&1};
	chomp $out;
	return $out;
}

sub run
{
	my ($cmd) = @_;
	my $out = qx{$cmd 2>&1};
	die("command failed: $cmd\n$out") if $?;
	return $out;
}

sub run_fails
{
	my ($cmd) = @_;
	my $out = qx{$cmd 2>&1};
	die("expected failure but command succeeded: $cmd") unless $?;
	return $out;
}

sub slurp { my $f = shift; open my $fh, '<', $f; local $/; return <$fh> }
sub spew  { my ($f, $c) = @_; open my $fh, '>', $f; print $fh $c; close $fh }
