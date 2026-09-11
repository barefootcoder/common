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

# What `/x-commit` appends to every message it writes, and thus what marks a commit as an agent's.
my $ATTRIB = <<'ATTR';
Generated, partially or fully, using [Claude Code](https://claude.ai/code)
-   model: Claude Opus 5 - claude-opus-5
ATTR
chomp $ATTRIB;


my $repo = build_repo(5);

# ----------------------------------------------------------------------------- propose

my $msgfile = "$repo/../msgs.txt";
run("$SCRIPT -r $repo -p -c 3 -o $msgfile");
ok -e $msgfile, "propose wrote a proposal file";

my $proposal = slurp($msgfile);
like $proposal, qr/the oldest 3 of 5 unpushed commits/, "proposal reports the right denominator";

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


# ----------------------------------------------------------------- hand-written commits

# Commits 1 and 3 here are hand-written; the rest carry the block an agent would have signed.
my $mixed   = build_repo(6, undef, [1, 3]);
my $mixfile = "$mixed/../mixed.txt";
run("$SCRIPT -r $mixed -p -c 5 -o $mixfile");
my $mixprop = slurp($mixfile);

like $mixprop, qr/3 of the oldest 5 unpushed commits/, "the denominator counts the range, not the blocks";
unlike $mixprop, qr/^commit number 1$/m, "a hand-written commit gets no editable block";
unlike $mixprop, qr/^commit number 3$/m, "...nor does a hand-written commit mid-range";
like $mixprop, qr/^#~ 2 hand-written/m, "the header reports how many were skipped";
like $mixprop, qr/^#~\s+\w+\s+commit number 1$/m, "the header names each skipped commit";
like $mixprop, qr/^commit number 2$/m, "an AI-authored commit in range is editable";
like $mixprop, qr/^commit number 5$/m, "...out to the end of the range";
unlike $mixprop, qr/^commit number 6$/m, "a commit above the range is still excluded";

my $allfile = "$mixed/../mixed-all.txt";
run("$SCRIPT -r $mixed -p -c 5 -H -o $allfile");
my $allprop = slurp($allfile);
like $allprop, qr/^commit number 1$/m, "-H brings the hand-written commits back";
like $allprop, qr/^commit number 3$/m, "-H brings back all of them";
unlike $allprop, qr/hand-written/, "-H leaves no skip report in the header";

# Carrying a skipped commit through untouched is the one failure here that would lose work.
my @before      = shas($mixed);
my $msg3_before = msg($mixed, $before[2]);

my $mix_edited = $mixprop;
$mix_edited =~ s/^commit number 2$/trimmed second/m or die("test bug: could not edit the mixed proposal");
$mix_edited =~ s/^commit number 5$/trimmed fifth/m  or die("test bug: could not edit the mixed proposal");
spew($mixfile, $mix_edited);
run("$SCRIPT -r $mixed -a $mixfile");

is git($mixed, 'rev-list --count HEAD'), 6, "all commits survive an apply that spans a skipped commit";
my @mix_after = shas($mixed);
is $mix_after[0], $before[0], "a hand-written commit below the edited range is not rewritten at all";
is msg($mixed, $mix_after[2]), $msg3_before, "a hand-written commit inside the range keeps its message";
my @subj = split /\n/, git($mixed, 'log --reverse --format=%s');
is $subj[1], 'trimmed second', "the edited message was applied";
is $subj[4], 'trimmed fifth', "...as was the newest one in range";
is $subj[5], 'commit number 6', "the tip keeps its message";

my $handmade = build_repo(3, undef, [1, 2, 3]);
my $refused  = run_fails("$SCRIPT -r $handmade -p -c 3 -o $handmade/../nope.txt");
like $refused, qr/all 3 commits in range are hand-written/, "a range with nothing AI-authored is refused";


done_testing;


######################################################################

sub build_repo
{
	my ($commits, $origin, $hand) = @_;
	my %hand = map { $_ => 1 } @{ $hand // [] };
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
		my $msg = "commit number $n\n\nThis body is far too verbose.";
		$msg .= "\n\n$ATTRIB" unless $hand{$n};
		git($r, qq{commit -q -m "$msg"});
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

sub shas { my $r = shift; return split /\n/, git($r, 'log --reverse --format=%H') }
sub msg  { my ($r, $sha) = @_; return git($r, "log -1 --format=%B $sha") }

sub slurp { my $f = shift; open my $fh, '<', $f; local $/; return <$fh> }
sub spew  { my ($f, $c) = @_; open my $fh, '>', $f; print $fh $c; close $fh }
