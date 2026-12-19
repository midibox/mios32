#!/usr/bin/perl -w
###############################################################################
# review_page.pl: assembles review/README.md and review/index.html of a
# MIOS32 application review - no AI involved (called by bin/review_gen.sh)
#
# Usage:
#    review_page.pl [--ai-behind <n>] <review-dir>
#
#    --ai-behind <n>  number of commits of the application between the AI
#                     part and the measured facts (computed by review_gen.sh)
#
# The page has the same layout for all MIOS32 applications:
#    title, one sentence purpose (AI), one line freshness
#    1. Checklist               expected tests and their results (measured),
#                               then the output of each test (collapsed)
#    2. Findings                measured findings (failed/missing tests, memory
#                               regions >= 90 %, stack estimates above the
#                               configured size, compiler warnings), memory
#                               infographic, then the findings of the AI
#    3. Architecture overview   purpose and architecture infographics, building
#                               blocks and tasks (AI)
#
# Input (in <review-dir>):
#    data/meta.txt, data/memusage.txt, data/stack_<core>.txt,
#    data/tests.txt, data/tests_expected.txt   measured (make gen_review)
#    data/tests/<level>_<name>.txt             output of each test (make gen_review)
#    memory.svg                                memory infographic (make gen_review)
#    ai/meta.txt (title=, generated=, commit=), ai/summary.md, ai/findings.md,
#    ai/architecture.md, ai/purpose.svg, ai/architecture.svg
#                                              AI agent (make gen_review_all)
#
# Missing AI files are replaced by a hint, so a review without AI is still
# complete for the measured part. index.html is README.md rendered as HTML
# (no external tools), because browsers show .md files as plain text.
###############################################################################

use strict;

my $ai_behind = -1;
if( @ARGV && $ARGV[0] eq "--ai-behind" ) { shift @ARGV; $ai_behind = shift @ARGV; }
die "Usage: $0 [--ai-behind <n>] <review-dir>\n" unless @ARGV == 1;
my $dir = $ARGV[0];

sub slurp { my $f = shift; open(my $h, '<', $f) or return undef; local $/; my $s = <$h>; close($h); return $s; }
sub kv {
  my %v; my $s = slurp(shift) // return \%v;
  foreach (split /\n/, $s) { $v{$1} = $2 if /^(\w+)=(.*)$/; }
  return \%v;
}
sub kb { my $b = shift; my $k = $b / 1024; return ($k == int($k)) ? sprintf("%d", $k) : sprintf("%.1f", $k); }
sub html { my $s = shift; $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; return $s; }

# UTF-8 bytes, the files are read as bytes as well
my %icon = (passed => "\xE2\x9C\x85", failed => "\xE2\x9D\x8C", skipped => "\xE2\x8F\xAD\xEF\xB8\x8F",
            missing => "\xE2\xAC\x9C", "not-run" => "\xE2\xAC\x9C", warn => "\xE2\x9A\xA0\xEF\xB8\x8F", info => "\xE2\x84\xB9\xEF\xB8\x8F");
my %core_short = (MBHP_CORE_STM32F4 => "STM32F407", MBHP_CORE_LPC17 => "LPC1769", MBHP_CORE_STM32 => "STM32F103");

my $facts = kv("$dir/data/meta.txt");
my $ai    = kv("$dir/ai/meta.txt");
(my $app_name = $facts->{app} // "") =~ s|.*/||;
my $title = $ai->{title} // $app_name;
my $have_ai = defined $ai->{commit};

###############################################################################
# freshness line
###############################################################################
my $facts_when = sprintf("%s, commit `%s`%s", $facts->{generated} // "?", $facts->{commit} // "?",
                         ($facts->{uncommitted_changes} // "no") eq "yes" ? " + uncommitted changes" : "");
my $ai_when;
if( !$have_ai ) {
  $ai_when = "$icon{warn} AI part not generated yet (`make gen_review_all`)";
} elsif( $ai_behind > 0 ) {
  $ai_when = "$icon{warn} AI part $ai->{generated}, commit `$ai->{commit}`: **$ai_behind newer commit(s), may be outdated** (`make gen_review_all`)";
} else {
  $ai_when = "AI part $ai->{generated}, commit `$ai->{commit}`" . ($ai_behind == 0 ? "" : " (freshness unknown)");
}
my $fresh = "Measured $facts_when (`make gen_review`) \xC2\xB7 $ai_when";

###############################################################################
# checklist: expected tests (data/tests_expected.txt) against the results
# of the test run (data/tests.txt)
###############################################################################
my (@tests, $tests_cores);
foreach (split /\n/, slurp("$dir/data/tests.txt") // "") {
  if( /^# cores=(.*)/ ) { $tests_cores = $1; next; }
  next if /^\s*(#|$)/;
  my ($level, $test, $result, $note) = split(/\|/, $_, 4);
  push @tests, [$level, $test, $result, $note // ""];
}
my @expected;
foreach (split /\n/, slurp("$dir/data/tests_expected.txt") // "") {
  next if /^\s*(#|$)/;
  my ($id, $what, $plan) = split(/\|/, $_, 3);
  push @expected, [$id, $what // "", $plan // ""];
}

my (@check, %seen);   # [id, what, result, note]
my %level_state = map { ($_->[0] => [$_->[2], $_->[3]]) } grep { $_->[1] eq "-" } @tests;
my %ran = map { ("$_->[0]/$_->[1]" => $_) } grep { $_->[1] ne "-" } @tests;
foreach my $e (@expected) {
  my ($id, $what, $plan) = @$e;
  my ($level) = split(m|/|, $id);
  $seen{$id} = 1;
  if( my $r = $ran{$id} ) {
    push @check, [$id, $what, $r->[2], $r->[3]];
  } elsif( defined $level_state{$level} && $level_state{$level}[0] eq "not-run" ) {
    push @check, [$id, $what, "not-run", "run ended early"];
  } else {
    push @check, [$id, $what, "missing", "not written yet" . ($plan ne "" ? " ($plan)" : "")];
  }
}
foreach my $r (grep { $_->[1] ne "-" } @tests) {
  my $id = "$r->[0]/$r->[1]";
  push @check, [$id, "-", $r->[2], "additional test" . ($r->[3] ne "" ? ", $r->[3]" : "")] unless $seen{$id};
}
# output of each test: the lines "  ok  <text>" and "  FAILED  <text>" are
# the single checks of a test, their number goes into the note
my %output;
foreach my $c (@check) {
  (my $f = $c->[0]) =~ s|/|_|;
  my $out = slurp("$dir/data/tests/$f.txt");
  next unless defined $out && $out =~ /\S/;
  $out =~ s/\s+$//;
  $output{$c->[0]} = $out;
  my $ok = () = $out =~ /^\s+ok\s{2,}\S/mg;
  my $bad = () = $out =~ /^\s+FAILED\s{2,}\S/mg;
  $c->[3] = join(", ", grep { $_ ne "" } $c->[3], sprintf("%d of %d checks ok", $ok, $ok + $bad)) if $ok + $bad;
}
my %count;
$count{$_->[2]}++ foreach @check;
my @failed  = map { $_->[0] } grep { $_->[2] eq "failed" } @check;
my @not_ran = map { $_->[0] } grep { $_->[2] !~ /^(passed|failed)$/ } @check;

###############################################################################
# measured findings
###############################################################################
my @cores;
foreach my $line (split /\n/, slurp("$dir/data/memusage.txt") // "") {
  next if $line =~ /^\s*(#|$)/;
  my ($core, @kv) = split(/\s+/, $line);
  push @cores, [$core, { map { split(/=/, $_, 2) } grep { /=/ } @kv }];
}

my @mfind;   # [icon, text]
push @mfind, [$icon{failed}, "Tests failed: " . join(", ", map { "`$_`" } @failed) . "."] if @failed;
push @mfind, [$icon{missing}, sprintf("%d of %d tests didn't run: %s.", scalar(@not_ran), scalar(@check),
              join(", ", map { "`$_`" } @not_ran))] if @not_ran;

my @full;
foreach my $c (@cores) {
  my ($core, $v) = @$c;
  my @r = (["Flash", $v->{flash_used}, $v->{flash_total}], ["RAM", $v->{ram_used}, $v->{ram_total}]);
  push @r, [$v->{ram2_name}, $v->{ram2_used}, $v->{ram2_total}] if defined $v->{ram2_name} && ($v->{ram2_total} // 0) > 0;
  my @x = map { sprintf("%s %d %% (%s KB free)", $_->[0], $_->[1] * 100 / $_->[2] + 0.5, kb($_->[2] - $_->[1])) }
          grep { defined $_->[1] && $_->[2] && $_->[1] / $_->[2] >= 0.90 } @r;
  push @full, ($core_short{$core} // $core) . ": " . join(", ", @x) if @x;
}
push @mfind, [$icon{warn}, "Memory nearly full (\xE2\x89\xA5 90 %): " . join("; ", @full) . "."] if @full;

my @stk;
foreach my $c (@cores) {
  my $core = $c->[0];
  my ($n, $over, $max) = (0, 0, 0);
  foreach (split /\n/, slurp("$dir/data/stack_$core.txt") // "") {
    next if /^\s*(#|$)/;
    my (undef, undef, $est, $size) = split(/\s+/);
    next unless $size;
    ++$n;
    if( $est > $size ) { ++$over; my $p = int($est * 100 / $size + 0.5); $max = $p if $p > $max; }
  }
  push @stk, sprintf("%s %d of %d tasks (up to %d %%)", $core_short{$core} // $core, $over, $n, $max) if $over;
}
push @mfind, [$icon{warn}, "Stack estimate above the configured size (static worst case): " . join("; ", @stk)
              . ". Details: `data/stack_<core>.txt`."] if @stk;

my @warn = map { ($core_short{$_->[0]} // $_->[0]) . " $_->[1]{warnings}" } grep { ($_->[1]{warnings} // 0) > 0 } @cores;
push @mfind, [$icon{info}, "Compiler warnings: " . join(", ", @warn) . "."] if @warn;

###############################################################################
# README.md
###############################################################################
sub ai_part {
  my ($file) = @_;
  my $s = slurp("$dir/ai/$file");
  return "_Not generated yet: `make gen_review_all`._\n" unless defined $s;
  $s =~ s/\s+$//;
  return "$s\n";
}
sub ai_svg {
  my ($file, $alt) = @_;
  return -f "$dir/ai/$file" ? "![$alt](ai/$file)\n\n" : "";
}

my $md = "# $title - Review\n\n";
my $summary = slurp("$dir/ai/summary.md");
if( defined $summary ) { $summary =~ s/\s+$//; $md .= "$summary\n\n"; }
$md .= "$fresh\n\n";

$md .= "## Checklist\n\n";
if( @check ) {
  my %label = (passed => "$icon{passed} passed", failed => "$icon{failed} **FAILED**", skipped => "$icon{skipped} skipped",
               missing => "$icon{missing} not available", "not-run" => "$icon{'not-run'} not run");
  $md .= "| Result | Test | Checks | Note |\n|---|---|---|---|\n";
  $md .= join("", map { sprintf("| %s | `%s` | %s | %s |\n", $label{$_->[2]} // $_->[2], $_->[0], $_->[1], $_->[3]) } @check);
  $md .= sprintf("\n%d expected \xC2\xB7 %d passed \xC2\xB7 %d failed \xC2\xB7 %d not run%s\n\n",
                 scalar(grep { $_->[3] !~ /^additional/ } @check), $count{passed} // 0, $count{failed} // 0, scalar(@not_ran),
                 defined $tests_cores && $tests_cores ne "" ? " \xC2\xB7 cores: " . join(", ", map { $core_short{$_} // $_ } split(/\s+/, $tests_cores)) : "");
  # output of each test, collapsed (<details> works on GitHub and in index.html)
  foreach my $c (grep { defined $output{$_->[0]} } @check) {
    $md .= sprintf("<details><summary>Output of <code>%s</code>: %s</summary>\n\n```text\n%s\n```\n\n</details>\n\n",
                   $c->[0], $c->[2], $output{$c->[0]});
  }
} else {
  $md .= "_Not run yet: `make gen_review`._\n\n";
}

$md .= "## Findings\n\n";
$md .= join("", map { "- $_->[0] $_->[1]\n" } @mfind) . "\n" if @mfind;
$md .= "![Memory consumption](memory.svg)\n\n" if -f "$dir/memory.svg";
$md .= ($have_ai ? "From the code review (AI, commit `$ai->{commit}`):\n\n" : "") . ai_part("findings.md") . "\n";

$md .= "## Architecture overview\n\n" . ai_svg("purpose.svg", "Purpose") . ai_svg("architecture.svg", "Architecture") . ai_part("architecture.md");

open(my $o, '>', "$dir/README.md") or die "ERROR: can't write $dir/README.md: $!\n";
print $o $md;
close($o);

###############################################################################
# index.html: README.md rendered as HTML, so every browser shows it formatted
# (browsers like Safari show .md files as plain text). Supports the Markdown
# subset of the review: headings, paragraphs, lists (with continuation
# lines), tables, images, `code`, **bold**, _italic_, [links](url), <url>.
###############################################################################
sub md_inline {
  my $s = shift;
  my @code;
  $s =~ s/`([^`]+)`/push(@code, $1); "\x00" . $#code . "\x00"/ge;   # protect code spans
  $s = html($s);
  $s =~ s/!\[([^\]]*)\]\(([^)\s]+)\)/<img src="$2" alt="$1">/g;
  $s =~ s/\[([^\]]+)\]\(([^)\s]+)\)/<a href="$2">$1<\/a>/g;
  $s =~ s/&lt;(https?:\/\/[^&\s]+)&gt;/<a href="$1">$1<\/a>/g;
  $s =~ s/\*\*(.+?)\*\*/<strong>$1<\/strong>/g;
  $s =~ s/(^|[\s(])_(\S(?:.*?\S)?)_(?=$|[\s.,;:!?)])/$1<em>$2<\/em>/g;
  $s =~ s/\x00(\d+)\x00/"<code>" . html($code[$1]) . "<\/code>"/ge;
  return $s;
}
sub md2html {
  my @l = split /\n/, shift;
  my @h;
  for(my $i = 0; $i < @l; ) {
    my $x = $l[$i];
    if( $x =~ /^\s*$/ ) { ++$i; next; }
    if( $x =~ /^<\/?details>|^<details><summary>/ ) {   # collapsed block: HTML passes through
      push @h, $x; ++$i; next;
    }
    if( $x =~ /^```/ ) {   # code block
      my @c;
      ++$i;
      while( $i < @l && $l[$i] !~ /^```/ ) { push @c, html($l[$i++]); }
      ++$i;
      push @h, "<pre><code>" . join("\n", @c) . "</code></pre>";
      next;
    }
    if( $x =~ /^(#{1,6})\s+(.*)/ ) {
      my $n = length($1);
      push @h, "<h$n>" . md_inline($2) . "</h$n>"; ++$i; next;
    }
    if( $x =~ /^\s*!\[[^\]]*\]\([^)]+\)\s*$/ ) {
      push @h, "<p class=\"img\">" . md_inline($x) . "</p>"; ++$i; next;
    }
    if( $x =~ /^\|/ ) {
      my @rows;
      while( $i < @l && $l[$i] =~ /^\|/ ) { push @rows, $l[$i++]; }
      push @h, "<table>";
      for(my $r = 0; $r < @rows; ++$r) {
        next if $rows[$r] =~ /^\|[\s|:-]+\|?\s*$/;   # separator line
        (my $row = $rows[$r]) =~ s/^\|//; $row =~ s/\|\s*$//;
        my $tag = $r == 0 ? "th" : "td";
        push @h, "<tr>" . join("", map { s/^\s+|\s+$//g; "<$tag>" . md_inline($_) . "</$tag>" } split(/\|/, $row)) . "</tr>";
      }
      push @h, "</table>";
      next;
    }
    if( $x =~ /^\s*([-*]|\d+\.)\s+/ ) {
      my $ol = $1 =~ /\d/;
      push @h, $ol ? "<ol>" : "<ul>";
      my $item;
      while( $i < @l ) {
        my $y = $l[$i];
        if( $y =~ /^\s*(?:[-*]|\d+\.)\s+(.*)/ ) {
          push @h, "<li>" . md_inline($item) . "</li>" if defined $item;
          $item = $1;
        } elsif( $y =~ /^\s+\S/ && defined $item ) {
          (my $c = $y) =~ s/^\s+//; $item .= " $c";
        } else {
          last;
        }
        ++$i;
      }
      push @h, "<li>" . md_inline($item) . "</li>" if defined $item;
      push @h, $ol ? "</ol>" : "</ul>";
      next;
    }
    my @p;
    while( $i < @l && $l[$i] !~ /^\s*$/ && $l[$i] !~ /^(#{1,6}\s|\||\s*([-*]|\d+\.)\s+)/ ) { push @p, $l[$i++]; }
    push @h, "<p>" . md_inline(join(" ", @p)) . "</p>";
  }
  return join("\n", @h) . "\n";
}

my $t = html($title);
my $body = md2html($md);
open($o, '>', "$dir/index.html") or die "ERROR: can't write $dir/index.html: $!\n";
print $o <<"EOF";
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$t - Review</title>
<style>
  body { font-family: -apple-system, "Segoe UI", Helvetica, Arial, sans-serif; margin: 0 auto; padding: 24px; max-width: 1000px; background: #f4f4f4; color: #191919; font-size: 15px; line-height: 1.5; }
  h1 { font-size: 26px; } h2 { font-size: 20px; margin-top: 36px; } h3 { font-size: 16px; }
  p.img img { display: block; max-width: 100%; height: auto; }
  table { border-collapse: collapse; font-size: 13px; background: #ffffff; margin: 8px 0 16px 0; }
  td, th { border: 1px solid #dddddd; padding: 6px 10px; text-align: left; vertical-align: top; }
  th { background: #f0f0f0; }
  td:first-child { white-space: nowrap; }
  code { font-family: ui-monospace, Menlo, Consolas, monospace; font-size: 13px; background: #e9e9e9; padding: 1px 4px; border-radius: 4px; white-space: nowrap; }
  pre { background: #ffffff; border: 1px solid #dddddd; padding: 8px 10px; overflow-x: auto; }
  pre code { background: none; padding: 0; white-space: pre; font-size: 12px; }
  details { margin: 4px 0; } summary { cursor: pointer; }
  a { color: #1a6fcf; }
  \@media (prefers-color-scheme: dark) {
    body { background: #0f0f0f; color: #efefef; }
    table { background: #191919; } th { background: #222222; }
    td, th { border-color: #3a3a3a; }
    code { background: #2a2a2a; }
    pre { background: #191919; border-color: #3a3a3a; } pre code { background: none; }
    a { color: #5aa2f0; }
  }
</style>
</head>
<body>
$body</body>
</html>
EOF
close($o);
