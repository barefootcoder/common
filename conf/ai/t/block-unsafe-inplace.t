#!/usr/bin/env perl

# Tests for block-unsafe-inplace: Claude Code PreToolUse hook for Bash
#
# Run:  prove -v ~/common/conf/ai/t/block-unsafe-inplace.t
#
# The hook blocks with exit 2 and allows with exit 0.  The interesting cases are
# the ones that must NOT block: `-i` is an ordinary option elsewhere and an
# ordinary character inside a perl script.

use 5.14.0;
use warnings;
use autodie;

use Test::More;
use JSON::MaybeXS qw(encode_json);
use File::Basename qw(dirname);
use Path::Class::Tiny;

my $HOOK = path(dirname(__FILE__))->parent->child('devtools', 'block-unsafe-inplace')->absolute;
ok -x $HOOK, "hook script exists and is executable";


# ============================================================
#  Test data
# ============================================================
#
# Each entry: [ label, expected, command ]

my @TESTS = (

	# ----- the plain unsafe forms -----
	[ 'perl -i, separate',          'block', q{perl -i -pe 's/a/b/' f}                              ],
	[ 'perl -i, bundled',           'block', q{perl -pi -e 's/a/b/' f}                              ],
	[ 'perl -i, after other flags', 'block', q{perl -w -i -pe 's/a/b/' f}                           ],
	[ 'perl -i with explicit loop', 'block', q{perl -i -e 'while (<>) { s/a/b/; print }' f}         ],
	[ 'sed -i',                     'block', q{sed -i 's/a/b/' f}                                   ],
	[ 'sed -i with -e',             'block', q{sed -i -e 's/a/b/' f}                                ],
	[ 'sed --in-place',             'block', q{sed --in-place 's/a/b/' f}                           ],
	[ 'sed -i bundled with -n',     'block', q{sed -ni 'p' f}                                       ],
	# BSD spelling: the '' is a separate token, so on GNU sed this really is unsafe
	[ "sed -i '' (BSD habit)",      'block', q{sed -i '' -e 's/a/b/' f}                             ],

	# ----- the safe forms -----
	[ 'perl -i.bak',                'pass',  q{perl -i.bak -pe 's/a/b/' f}                          ],
	[ 'perl -pi.bak bundled',       'pass',  q{perl -pi.bak -e 's/a/b/' f}                          ],
	[ 'perl -i~',                   'pass',  q{perl -i~ -pe 's/a/b/' f}                             ],
	[ 'sed -i.bak',                 'pass',  q{sed -i.bak 's/a/b/' f}                               ],
	[ 'sed --in-place=.bak',        'pass',  q{sed --in-place=.bak 's/a/b/' f}                      ],

	# ----- `-i` that is not an in-place switch at all -----
	[ 'grep -i',                    'pass',  q{grep -i pattern file}                                ],
	[ 'ssh -i identity file',       'pass',  q{ssh -i ~/.ssh/id_ed25519 host uptime}                ],
	[ 'sort -i',                    'pass',  q{sort -i file}                                        ],

	# ----- `-i` inside the perl script -----
	[ '-i inside a substitution',   'pass',  q{perl -pe 's/-i//' f}                                 ],
	[ '-i inside a printed string', 'pass',  q{perl -e 'print "perl -i -pe"'}                       ],
	[ '-i in a -e after a module',  'pass',  q{perl -MJSON::PP -e 'print q{-i}'}                     ],

	# ----- switches that swallow an argument -----
	[ '-I takes the next token',    'pass',  q{perl -I lib -e 'print 1'}                            ],
	[ '-m takes the next token',    'pass',  q{perl -m strict -e 'print 1'}                         ],
	[ 'safe -i after -I',           'pass',  q{perl -I lib -i.bak -pe 's/a/b/' f}                   ],
	[ 'unsafe -i after -I',         'block', q{perl -I lib -i -pe 's/a/b/' f}                       ],

	# ----- wrappers and compound commands -----
	[ 'absolute path to perl',      'block', q{/usr/bin/perl -i -pe 's/a/b/' f}                     ],
	[ 'sudo wrapper',               'block', q{sudo perl -i -pe 's/a/b/' f}                         ],
	[ 'xargs wrapper',              'block', q{ls | xargs perl -i -pe 's/a/b/'}                     ],
	[ 'find -exec',                 'block', q{find . -name '*.md' -exec perl -i -pe 's/a/b/' {} \;} ],
	[ 'after &&',                   'block', q{cd /tmp && perl -i -pe 's/a/b/' f}                   ],
	[ 'after a pipe',               'block', q{cat f | sed -i 's/a/b/' g}                           ],
	[ 'safe form after &&',         'pass',  q{cd /tmp && perl -i.bak -pe 's/a/b/' f}               ],

	# ----- one level of shell nesting -----
	[ 'bash -c',                    'block', q{bash -c "perl -i -pe 's/a/b/' f"}                    ],
	[ 'bash -lc bundled',           'block', q{bash -lc "sed -i 's/a/b/' f"}                        ],
	[ 'bash -c, safe form',         'pass',  q{bash -c "perl -i.bak -pe 's/a/b/' f"}                ],

	# ----- heredocs: a script body counts, a data body does not -----
	[ 'ssh bash -s heredoc',        'block', join("\n",
	                                          q{ssh avalir bash -s <<'EOF'},
	                                          q{perl -i -pe 's/a/b/' f},
	                                          q{EOF})                                               ],
	[ 'ssh bash -s, safe form',     'pass',  join("\n",
	                                          q{ssh avalir bash -s <<'EOF'},
	                                          q{perl -i.bak -pe 's/a/b/' f},
	                                          q{EOF})                                               ],
	[ 'doc body merely quoting it', 'pass',  join("\n",
	                                          q{cat > doc.md <<'EOF'},
	                                          q{Never run `perl -i` without a suffix.},
	                                          q{EOF})                                               ],

	# ----- ordinary commands that must stay out of the way -----
	[ 'sed with no -i',             'pass',  q{sed -n '1,5p' f}                                     ],
	[ 'perl with no -i',            'pass',  q{perl -ne 'print if /x/' f}                           ],
	[ 'perl running a script',      'pass',  q{perl t/env.t}                                        ],
	[ 'echo mentioning it',         'pass',  q{echo "use perl -i to edit"}                          ],
	[ 'empty command',              'pass',  q{}                                                    ],

	# ----- the command that destroyed TODO.md on 2026-09-14 -----
	[ 'the original casualty',      'block',
	  q{perl -i -e 'local $/; my $t = <>; $t =~ s/foo/bar/; print $t' TODO.md}                       ],
);


# ============================================================
#  Harness
# ============================================================

sub run_hook
{
	my ($command) = @_;

	my $payload = encode_json({
			tool_name  => 'Bash',
			tool_input => { command => $command },
	});

	# autodie doesn't cover the close() exit status we actually want here
	no autodie;
	open(my $pipe, '|-', "$HOOK >/dev/null 2>&1") or die "cannot run hook: $!";
	print $pipe $payload;
	close($pipe);

	return ($? >> 8) == 2 ? 'block' : 'pass';
}

foreach my $test (@TESTS)
{
	my ($label, $expected, $command) = @$test;

	is run_hook($command), $expected, $label;
}

{
	my $payload = encode_json({
			tool_name  => 'Write',
			tool_input => { file_path => '/tmp/x', content => q{perl -i -pe 's/a/b/' f} },
	});

	no autodie;
	open(my $pipe, '|-', "$HOOK >/dev/null 2>&1") or die "cannot run hook: $!";
	print $pipe $payload;
	close($pipe);

	is $? >> 8, 0, 'ignores tools other than Bash';
}

# A payload it cannot make sense of must never be why a command is lost.
{
	no autodie;
	open(my $pipe, '|-', "$HOOK >/dev/null 2>&1") or die "cannot run hook: $!";
	print $pipe 'not json at all';
	close($pipe);

	is $? >> 8, 0, 'fails open on an unparseable payload';
}

done_testing();
