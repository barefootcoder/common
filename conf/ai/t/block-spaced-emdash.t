#!/usr/bin/env perl

# Tests for block-spaced-emdash: Claude Code PreToolUse hook
#
# Run:  prove -v ~/common/conf/ai/t/block-spaced-emdash.t
#
# Each test feeds a JSON hook payload to the script on stdin and checks whether
# it blocks (exit 2) or allows (exit 0).  The interesting cases are the ones
# that must NOT block: a spaced ASCII "--" is legitimate syntax in a command
# line, and the hook leans on two things to tell them apart: prose position
# (comments, POD, TT comments, markdown outside fences) and backtick quoting.

use 5.14.0;
use warnings;
use autodie;

use Test::More;
use JSON::MaybeXS qw(encode_json);
use File::Basename qw(dirname);
use Path::Class::Tiny;

my $HOOK = path(dirname(__FILE__))->parent->child('devtools', 'block-spaced-emdash')->absolute;
ok -x $HOOK, "hook script exists and is executable";


# ============================================================
#  Test data
# ============================================================
#
# Each entry: [ label, expected, tool, filename, text ]
# expected: 'block' = hook exits 2 (write rejected)
#           'pass'  = hook exits 0 (write allowed)
#
# Text is assembled with concatenation in places purely so that this file does
# not itself trip the hook it is testing.

my $DASH = '-' . '-';

my @TESTS = (

	# ----- the em-dash glyph: the original behavior, kept intact -----
	[ 'glyph, spaced',                 'block', Write => 'a.md',  "some text \x{2014} more\n"          ],
	[ 'glyph, tight',                  'pass',  Write => 'a.md',  "some text\x{2014}more\n"            ],
	[ 'en-dash spaced (number range)', 'pass',  Write => 'a.md',  "Mon \x{2013} Fri\n"                 ],

	# ----- ASCII in prose: real examples from the CLASS-814 commit -----
	[ 'perl comment',                  'block', Write => 'x.pm',
	  "    # The content rides STDIN $DASH putting it in the command\n"                                ],
	[ 'comment banner',                'block', Write => 'x.pm',
	  "# mark_run_sql $DASH the `push_tasks` INSERT\n"                                                 ],
	[ 'markdown bullet',               'block', Write => 'TODO.md',
	  "- **anytime** $DASH CLASS-814: drive the staging final phase\n"                                 ],
	[ 'markdown heading',              'block', Write => 'a.md',
	  "## The trunk premise is dead $DASH read this first\n"                                           ],
	[ 'POD body',                      'block', Write => 'x.pm',
	  "=head2 thing\n\nTooling-only $DASH never loaded by the web app.\n\n=cut\n"                       ],
	[ 'template toolkit comment',      'block', Write => 'script.tt',
	  "[%# opener\n    detachment further down $DASH see `x`. -%]\n"                                    ],
	[ 'shell comment',                 'block', Write => 'x.sh',
	  "# marking happens inside the script $DASH after the payload\n"                                  ],

	# ----- must NOT block: genuine command lines and syntax -----
	[ 'bash set -- in code',           'pass',  Write => 'x.sh',  "    set $DASH --db-type rpt\n"      ],
	[ 'CLI separator in code',         'pass',  Write => 'x.tt',
	  "    devtools/push-command-run --db-env \$e --final 814 $DASH \\\n"                              ],
	[ 'CLI backticked in a comment',   'pass',  Write => 'x.pm',
	  "# run `bin/ce-dbsh --db-env trunk $DASH -e 'select 1'` to check\n"                              ],
	[ 'indented SQL comment',          'pass',  Write => 'x.sql', "    $DASH this is a note\n"          ],
	[ 'markdown fenced block',         'pass',  Write => 'a.md',
	  "text\n```\nce-dbsh --db-user x $DASH -e 'DROP TABLE y'\n```\nmore\n"                             ],
	[ 'TT opener inside perl string',  'pass',  Write => 'x.pm',
	  "my \$s = '[%#';   # a template comment opener $DASH as data\n"                                   ],
	[ 'switch mention, no spaced dash','pass',  Write => 'x.pm',  "# pass --dry-run to be safe\n"      ],
	[ 'em-dash spelled tight',         'pass',  Write => 'x.pm',  "# old school${DASH}I'm used to it\n" ],

	# ----- Edit fragments (new_string, with no surrounding file context) -----
	[ 'Edit fragment, comment',        'block', Edit  => 'x.pm',
	  "    # cleanup $DASH we're long gone by then\n"                                                   ],
	[ 'Edit fragment, code line',      'pass',  Edit  => 'x.pm',
	  "    system('cmd', '--', \$arg);\n"                                                               ],
);


# ============================================================
#  Harness
# ============================================================

sub run_hook
{
	my ($tool, $file, $text) = @_;

	my $payload = encode_json({
			tool_name  => $tool,
			tool_input => {
				file_path => "/tmp/$file",
				($tool eq 'Write' ? (content => $text) : (new_string => $text)),
			},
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
	my ($label, $expected, $tool, $file, $text) = @$test;

	is run_hook($tool, $file, $text), $expected, $label;
}

# The hook must not reject its own source: it is full of prose about dashes,
# and every literal in it is backticked for exactly that reason.
{
	my $own = path($HOOK)->slurp_utf8;
	is run_hook(Write => 'block-spaced-emdash', $own), 'pass', 'hook accepts its own source';
}

done_testing();
