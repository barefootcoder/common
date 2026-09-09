# Modifying myperl

## Before You Touch Anything

### Run the tests first

```
t myperl
```

This establishes a baseline, so that a failure after your changes is distinguishable from a pre-existing one. The full suite runs in about 4 seconds.

### Use TDD

**Test-driven development is required.** Use the `/x-tdd` skill.

myperl is used by nearly every script in this repository: if it breaks, everything breaks. Run `t myperl` at every step of the cycle, and confirm your new test is the only one failing before you write any code.

## Module Architecture

```
myperl::Pxb          command execution (sh, shw) + path utilities
    |
myperl::Script       script infrastructure ($ME, %OPT, opts, fatal)
    |
myperl               core imports (strict, warnings, utf8, utilities)
    |
myperl::Declare      class syntax (MooseX::Declare integration)
myperl::Classlet     enhanced OOP keywords (rw, via, by)
```

### `perl/myperl.pm`: Core Framework

The `import` method uses `Import::Into` and `Sub::Install` to push pragmas, modules, and utility functions into the caller's namespace.

**Three import tiers**:
- **Always imported**: `strict`, `warnings` (FATAL), `utf8`, `feature ':5.14'`, `Const::Fast`, `Scalar::Util`, `List::Util`, `List::MoreUtils`, `Debuggit`
- **Imported unless `NO_SYNTAX`** (the second `import_list_into` call, gated by `$NO_SYNTAX`): `CLASS`, `Syntax::Keyword::Try`, `Path::Class::Tiny`, `Perl6::Gather`, `myperl::Declare`, `Method::Signatures`
- **Autoloaded** (`%autoload_funcs`; the module loads only when the function is called): `form`, `str2time`, `time2str`, `basename`, `menu`, plus `date`, `today`, `datetime`, `now`, and the `Date::Easy::Units` functions.  `glob` is lazy too but lives outside the hash: it is a `CORE::GLOBAL::glob` override.

**Utility functions** defined directly in myperl.pm: `title_case`, `round`, `slurp`, `expand`, `unipad`, `prompt`, `confirm`

**Import arguments** (`use myperl DEBUG => 2`, `NO_SYNTAX => 1`, `ONLY => [...]`, etc.) are handled via `%PASS_THRU` and `%PASS_UNLESS` hashes at the top of the file.

### `perl/myperl/Script.pm`: Script Infrastructure

Can only be loaded from `package main`.

**Exports**: `$ME`, `%OPT`, `opts`, `fatal`, `usage_error`, `color_msg` (add to `@EXPORT` and define the sub to add another)

- Sets up UTF-8 on STDIN/STDOUT/STDERR and enables autoflush
- Passes through to `myperl::import` with `NO_SYNTAX => 1` (for faster startup)
- `opts` parses a heredoc spec using `Getopt::Std` (single-character options only)
- Any args passed to `use myperl::Script` (like `DEBUG => 2`) are forwarded to myperl

### `perl/myperl/Pxb.pm`: Command Execution Layer

**Exports**: Everything from PerlX::bash (`bash`, `shq`, `pwd`, `head`, `tail`, `tempfile`), everything from Path::Class::Tiny (`path`, `file`, `dir`, `tempdir`), plus its own `sh` and `shw`; new exports go in `@EXPORT`.

- When loaded from `main`, passes through to `myperl::Script::import`
- When loaded from another package, exports the `Path` type (for use in Moose/CLASS attributes)
- `sh()` is context-sensitive: void context runs the command, scalar returns a string, list returns lines
- `shw()` always splits on whitespace (words)
- The `-D` debug feature: when `$OPT{D}` is set, `_dash_x` prints each command to STDERR before running it

### `perl/myperl/Classlet.pm`: Enhanced OOP

Extends Moops to provide a cleaner class syntax with attribute keywords.

**Keywords**: `rw`, `via`, `by`, `per`, `as`, `set`, `clear`, `check`, `Array`, `Hash`, `builds`

- `_pre_has` intercepts Moose's `has` to inject defaults (e.g. `is => 'ro'`, `required => 1`) and handle native traits
- `builds` is syntactic sugar for `has` with `lazy => 1`
- `with` is context-sensitive: in list context it's Moose role composition, in scalar context it's the `default` property

**Where to make changes**:
- Adding a new attribute keyword: define the sub in `myperl::Classlet::keywords`, add to `@EXPORT`
- Changing default attribute behavior: modify `_pre_has`
- Adding a new `has` wrapper (like `builds`): define the sub and add a `_wrap_caller_func` call in `import`

### `perl/myperl/Declare.pm`: Class Syntax

Integrates MooseX::Declare so you can write `class Foo { ... }` and `role Bar { ... }`. Loads the full myperl import set plus Moose ecosystem modules into classes.

**Rarely modified.** Changes here would involve adding new modules that should be available inside every class declaration.

## Test Infrastructure

### Test Files

Tests live in `perl/myperl/t/`, one or more per module area, named for what they cover (`round.t`, `classlet.t`, `pxb.t`, `dates.t` for Date::Easy, `templ.t` for myperl::Template, ...). The ones whose names don't say:

| Test file | What it covers |
|-----------|---------------|
| `load.t` | Basic `use_ok` for all modules |
| `inside.t` | Syntax snippets work inside `use myperl` |
| `outside.t` | Syntax snippets work outside classes (in main) |
| `args.t` | Import arguments (DEBUG, NO_SYNTAX, ONLY, NoFatalWarns) |

### Test Helper: `Test::myperl`

Located at `perl/myperl/t/Test/myperl.pm`. Provides functions for testing Perl snippets in a subprocess:

```perl
use File::Basename;
use lib dirname($0);
use Test::myperl;
```

**Key functions**:

- **`perl_output_is($name, $expected, $code, @args)`**: runs `$code` as a Perl one-liner, asserts STDOUT matches `$expected`
- **`perl_no_output($name, $code, @args)`**: asserts the code produces no STDOUT
- **`perl_error_is($name, $expected, $code, @args)`**: asserts STDERR matches `$expected` (string or regex)
- **`perl_no_error($name, $code, @args)`**: asserts the code produces no STDERR
- **`perl_combined_is($name, $expected, $code, @args)`**: asserts combined STDOUT+STDERR
- **`perl_exit_is($name, $expected, $code, @args)`**: asserts exit code
- **`test_snippet($snippet)`**: checks a snippet against `%ALL_SNIPPETS` (used by inside.t/outside.t)

The `@args` are passed as command-line arguments to the Perl subprocess (useful for testing `opts` parsing, e.g. `'-a'`, `'-c'`, `'foo'`).

**Snippet hashes** define code fragments and their expected behavior:
- `%COMMON_SNIPPETS`: basics (strict, warnings, utf8, say, given/when)
- `%CLASSLET_SNIPPETS`: Classlet-specific syntax
- `%ALL_SNIPPETS`: everything including advanced syntax (Const::Fast, Path::Class::Tiny, class, try/catch, etc.)

### Writing a New Test

**For a utility function** (like `round`, `title_case`): `use myperl;` and `use Test::Most 0.25;`, then call the function directly. See `round.t`.

**For a Script/Pxb feature** (needs subprocess testing): after the `Test::myperl` preamble above, expected output and code go as two heredocs, with subprocess args last:

```perl
perl_output_is( "description", <<OUT, <<'END', qw< -a arg1 > );
expected output
OUT
    use myperl::Pxb;
    opts <<"-";
        [-a] <arg>
        -a : some flag
-
    say "something using $OPT{a} and @ARGV";
END
```

**For a new import or syntax feature**:

Add the snippet to `%ALL_SNIPPETS` (or `%CLASSLET_SNIPPETS`) in `Test::myperl`, then the existing `inside.t` and `outside.t` tests will automatically verify it compiles correctly.

## Common Modification Scenarios

### Adding a new utility function to myperl

1. Define the sub in `perl/myperl.pm`
2. Add the function name to the `foreach` loop that calls `Sub::Install::install_sub`

### Adding a new autoloaded function

1. Add to the `%autoload_funcs` hash in `perl/myperl.pm`
2. If the function takes no arguments, add its name to `%autoload_protos` as well, so the stub carries a `()` prototype baked in at creation.  A prototype attached after the sub exists does not set the compiler's flags, and calls to it then fail to compile.
3. Test per the `autoload.t` pattern: verify module not loaded, call function, verify module now loaded

### Adding a new module to the always-imported set

1. Add the module to the first `import_list_into` call in `myperl.pm`'s `import` sub
2. Minimum version: `'Module::Name' => 1.23 =>`.  Specific imports: `'Module::Name' => [ qw< func1 func2 > ]`

## Dependencies

When a new feature requires a CPAN module:

- **For utility functions**: Use lazy loading (`require Module` inside the sub).
- **For the cpanfile**: Add the dependency to `/cpanfile` under the appropriate feature group, then install with `bin/myperl-cpm <feature>`.
