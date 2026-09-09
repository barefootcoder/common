# Writing Pxb Scripts

## Getting Started

**Always start from the template**: `templates/pxb-script`

Copy it to `bin/<your-script-name>`, make it executable, and edit from there.

```perl
#! /usr/bin/env perl

use myperl::Pxb;
use autodie ':all';

const my $CONST => 'Some Constant';


opts <<'-';
	[-avD] [-n <num>] { -e <pattern> | <pattern> } <file> [...]
	-a : do a thing (default: don't do that thing)
	-v : be more verbose
	-D : debug mode (implies -v)
	-n : do a thing <num> times
	-e : next arg is the <pattern>, even if it starts with -
	<pattern> : Perl-style regex
	<file>    : one or more files to process
-
$OPT{v} = 1 if $OPT{D};
$OPT{n} //= 1;

my $regex = $OPT{e} // shift // usage_error('must supply regex');
$regex = qr/$regex/;
my @files = map { file($_) } @ARGV or usage_error("must supply at least one file");


sh(cmd => -v => @files);
```

1. **Strip what you don't need**: unused constants, unused options.
2. **Add helper subs at the bottom**: Local functions go after the main body, in snake_case with Allman bracing.

## What `use myperl::Pxb` Provides

`myperl::Pxb` loads `myperl::Script` (which loads `myperl`), then adds command execution on top.

### From myperl (core)

Automatically imported pragmas and modules:
- `strict`, `warnings` (FATAL), `utf8`, `feature ':5.14'`
- `Const::Fast`: `const my $X => value;`
- `Scalar::Util`: `blessed`
- `List::Util`: `first`, `max`, `min`, `reduce`, `shuffle`, `sum`
- `List::MoreUtils`: `apply`, `zip`, `uniq`
- `Debuggit`: `debuggit(LEVEL => "message", ...)`

Autoloaded functions (module loads only if called):
- `form()` (Perl6::Form): formatted text output
- `str2time()` (Date::Parse), `time2str()` (Date::Format)
- `basename()` (File::Basename)
- `menu()` (myperl::Menu)
- `slurp()`: reads a file, defaults to UTF-8
- `prompt()`, `confirm()`
- `title_case()`, `round()`, `expand()`, `unipad()`

Note: `myperl::Script` (and therefore `myperl::Pxb`) uses `NO_SYNTAX => 1`, which skips the heavier syntax modules (CLASS, Syntax::Keyword::Try, Method::Signatures, Date::Easy, Perl6::Gather, etc.) for faster startup. Add them explicitly with `use` if needed.

### From myperl::Script

- **`$ME`**: basename of the script (for error messages)
- **`%OPT`**: hash of parsed command-line option values
- **`opts`**: declarative option/usage parser (see below)
- **`fatal($msg)`**: print `$ME: $msg` to STDERR and exit 1
- **`usage_error($msg)`**: like `fatal` but exits 2 and suggests `-h`
- **`color_msg($color, $msg)`**: colored terminal output (auto-detects TTY)

### From myperl::Pxb

- **`sh()`**: context-sensitive command execution (the main workhorse)
- **`shw()`**: like `sh` but splits output on whitespace instead of lines
- **`bash()`**: the underlying PerlX::bash function (lower-level)
- **`shq()`**: shell-quote a string (wraps in single quotes)
- **`head()`**, **`tail()`**: array slicing utilities (not file reading)
- **`path()`**, **`file()`**, **`dir()`**: Path::Class::Tiny constructors
- **`tempfile()`**, **`tempdir()`**

## `opts` Reference

The `opts` function parses a heredoc spec to define options, build help text, and parse `@ARGV`. Uses Getopt::Std internally (single-character options only).

### Rules

- **First line** is the usage line (shows up in `-h` output).
- **Option lines** start with `-` followed by a single character. If the description contains `<angle brackets>`, the option takes an argument; otherwise it's boolean.
- **Post-option lines** (after the first non-`-` line) are descriptive text shown in help.
- A `-h` option is automatically added.
- Options end up in `%OPT` keyed by their character. `@ARGV` retains positional args.
- Use `<<'-'` (single-quoted delimiter) normally. Use `<<"-"` (double-quoted) only if you need variable interpolation in the spec.

### Option Defaults

```perl
$OPT{n} = 10;
opts <<"-";
    [-n <N>]
    -n : number of items (default: $OPT{n})
-
```

## `sh()` Reference

### Context Determines Return Value

```perl
# Void context: output goes to terminal
sh(ls => -la => $dir);

# Scalar context: output returned as one string (chomped)
my $hostname = sh('hostname');

# List context: output returned as array of lines (each chomped)
my @files = sh(find => $dir => -type => 'f');

# Word splitting: use shw() instead of sh()
my ($date, $mode, $size) = shw(stat => -c => "%Y %f %s", $file);
```

### Argument Passing

Arguments are passed as a flat list.

```perl
# Path objects are auto-quoted (handles spaces in filenames)
my $f = file("~/My Documents/file.txt");
sh(cat => $f);

# Shell operators as separate string arguments
sh(echo => "foo", '|', cat => );
sh(echo => "foo", '>/dev/null');

# Explicit shell quoting with shq()
sh(echo => shq(">not-a-redirect"));

# Run via bash -c for complex shell syntax
sh(bash => -c => "diff <(sort $f1) <(sort $f2)");

# Bash options for the command itself
sh(bash => -c => -O => extglob => $cmd);
```

### `head` and `tail`

```perl
# head/tail work on arrays, not files
my @top3 = head 3 => sh(some_cmd => );
my @last2 = tail -2 => sh(some_cmd => );
```

### The `-D` Debug Pattern

When a script has `-D` (debug mode) and the user passes it, `sh()` automatically prints each command to STDERR prefixed with `+` (like `bash -x`).

## Other Available Functions

### Path Operations

`path()`, `file()`, and `dir()` all return Path::Class::Tiny objects:

```perl
my $p = path("~/some/file.txt");

$p->slurp;
$p->spew($content);
$p->parent;
$p->child("subdir");
-e $p;                                 # file tests work normally
```

### Interactive Prompting

```perl
exit unless confirm("Are you sure?");   # returns 1 or 0

my $name = prompt("Enter name:", default => "world");
```

### Temp Files

```perl
my $tmp = tempfile;                     # auto-cleaned on exit
$tmp->spew($data);

# Named template, not auto-cleaned
my $log = tempfile(TEMPLATE => "$ME-log.XXXXXX", UNLINK => 0);
```

### Debugging

```perl
debuggit(4 => "structure:", DUMP => \%hash);
```

## Troubleshooting

- **Module not found**: Run `bin/myperl-cpm myperl` to install dependencies
- **autodie conflicts**: myperl scripts use `autodie`; don't manually check `open()` return values
- **`sh()` errors**: Commands that exit non-zero throw exceptions when using `-e` switch; without it, check `$?` or return value
