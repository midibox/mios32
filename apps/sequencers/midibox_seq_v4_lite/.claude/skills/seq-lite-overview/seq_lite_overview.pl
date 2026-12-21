#!/usr/bin/env perl
# Generates the MIDIbox SEQ V4 Lite application overview (inline SVG, user point of view) for the page
# https://www.ucapps.de/midibox_seq_lite.html, whose source is ucapps/midibox_seq_lite.md in the mios8 repository.
# Style: the overview of MIDIbox SEQ V4 (skill seq-overview of ../midibox_seq_v4) and the architecture diagrams
# of ucapps/mios32_c.md and ucapps/mios8_c.md (CSS classes ".arch ...").
#
#   perl seq_lite_overview.pl                     print the <div class="arch"> block
#   perl seq_lite_overview.pl --update [<file>]   replace the block in <file>; default:
#                                                 $MIOS8_PATH/ucapps/midibox_seq_lite.md, else
#                                                 ../mios8/ucapps/midibox_seq_lite.md next to this mios32 repository
use strict;
use warnings;
use utf8;
use File::Basename qw(dirname);
use File::Spec;
use Cwd qw(abs_path);
binmode(STDOUT, ':encoding(UTF-8)');

my $W  = 960;
my $CW = 7.25;    # width of a monospace character (12px)
my ($IN, $SEQ, $FX, $OUT, $STO) = ('#1d6f9a', '#9bb21e', '#8a5cb8', '#a5793a', '#13958f');
my @out;

sub e { my $s = shift; $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; return $s; }
sub o { push @out, shift; }
sub r0 { return sprintf('%.0f', shift); }    # round like Python's round()/"{:.0f}"

sub band {
  my ($x, $y, $w, $h, $col, $title, $note) = @_;
  o(qq{<rect x="$x" y="$y" width="$w" height="$h" rx="8" class="band"/>});
  o(qq{<rect x="$x" y="$y" width="6" height="$h" rx="3" fill="$col"/>});
  o(sprintf('<text x="%s" y="%s" class="t">%s</text>', $x + 20, $y + 26, e($title)));
  if (defined $note) {
    o(sprintf('<text x="%s" y="%s" class="d">%s</text>', $x + 20 + r0(length($title) * 9.6) + 12, $y + 26, e($note)));
  }
}

sub card {
  my ($x, $y, $w, $h, $col, $title, @lines) = @_;
  o(qq{<rect x="$x" y="$y" width="$w" height="$h" rx="6" class="sub"/>});
  o(qq{<rect x="$x" y="$y" width="4" height="$h" rx="2" fill="$col"/>});
  o(sprintf('<text x="%s" y="%s" class="b">%s</text>', $x + 14, $y + 21, e($title)));
  for my $i (0 .. $#lines) {
    o(sprintf('<text x="%s" y="%s" class="d">%s</text>', $x + 14, $y + 40 + $i * 17, e($lines[$i])));
  }
}

sub chip_w { return r0(length(shift) * $CW + 14); }

sub chip {
  my ($x, $y, $label, $col) = @_;
  my $w = chip_w($label);
  o(qq{<rect x="$x" y="$y" width="$w" height="24" rx="4" class="chip" stroke="$col"/>});
  o(sprintf('<text x="%s" y="%s" class="c" text-anchor="middle">%s</text>', r0($x + $w / 2), $y + 16, e($label)));
  return $w;
}

sub chips {
  my ($x0, $y, $labels, $col, $xmax) = @_;
  my $x = $x0;
  for my $l (@$labels) {
    my $w = chip_w($l);
    if ($x + $w > $xmax) { $x = $x0; $y += 30; }
    chip($x, $y, $l, $col);
    $x += $w + 6;
  }
  return $y + 24;
}

sub arrow {
  my ($x1, $x2, $y, $col) = @_;
  o(sprintf('<line x1="%s" y1="%s" x2="%s" y2="%s" stroke="%s" stroke-width="3"/>', $x1, $y, $x2 - 8, $y, $col));
  o(sprintf('<path d="M%s,%s L%s,%s L%s,%s Z" fill="%s"/>', $x2 - 10, $y - 7, $x2, $y, $x2 - 10, $y + 7, $col));
}

sub set_height {    # replace height="0" of a placeholder band (rect and accent bar)
  my ($idx, $h) = @_;
  $out[$_] =~ s/height="0"/height="$h"/ for ($idx, $idx + 1);
}


# ---------------------------------------------------------------- columns
my ($LX, $LW) = (0, 222);      # inputs
my ($MX, $MW) = (252, 456);    # sequencer
my ($RX, $RW) = (738, 222);    # outputs
my $TOP = 0;

# ---------------------------------------------------------------- inputs (left)
my $lband = scalar @out;
band($LX, $TOP, $LW, 0, $IN, 'You and your gear');
my @cards_in = (
  ['Front panel', 150, '48 buttons and 64 LEDs,', 'a dedicated button for', 'each function, no LCD,', '16 buttons for the steps,',
   'optional BPM encoder and', 'button/LED matrix (BLM)'],
  ['MIDI keyboard', 116, 'MIDI IN, USB or OSC', "\x{2192} step and live recording", "\x{2192} transpose", "\x{2192} IN-OUT forwarding"],
  ['Clock', 116, 'tap tempo, or slave of an', 'external MIDI clock', '(switches automatically),', 'start synced to the next bar'],
  ['Remote control', 98, 'OSC over Ethernet,', 'terminal of MIOS Studio', '(sessions, scripts)'],
);
my $y = $TOP + 44;
for my $c (@cards_in) {
  my ($t, $h, @lines) = @$c;
  card($LX + 14, $y, $LW - 28, $h, $IN, $t, @lines);
  $y += $h + 10;
}
my $lend = $y;

# ---------------------------------------------------------------- sequencer (middle)
my $mband = scalar @out;
band($MX, $TOP, $MW, 0, $SEQ, 'MIDIbox SEQ V4 Lite', 'never stops playing');
my ($x0, $xm) = ($MX + 14, $MX + $MW - 14);
$y = $TOP + 44;
# two sequences
o(sprintf('<rect x="%s" y="%s" width="%s" height="96" rx="6" class="sub"/>', $x0, $y, $MW - 28));
o(sprintf('<rect x="%s" y="%s" width="4" height="96" rx="2" fill="%s"/>', $x0, $y, $SEQ));
o(sprintf('<text x="%s" y="%s" class="b">2 sequences play at the same time</text>', $x0 + 14, $y + 21));
o(sprintf('<text x="%s" y="%s" class="d">own MIDI channel, length, effects and mute, editable together</text>', $x0 + 14, $y + 38));
my $gw = ($MW - 28 - 28 - 8) / 2;
for my $i (0 .. 1) {
  my $gx = $x0 + 14 + $i * ($gw + 8);
  o(sprintf('<rect x="%s" y="%s" width="%s" height="34" rx="4" class="chip" stroke="%s"/>', r0($gx), $y + 50, r0($gw), $SEQ));
  o(sprintf('<text x="%s" y="%s" class="c" text-anchor="middle">Seq%d</text>', r0($gx + $gw / 2), $y + 64, $i + 1));
  o(sprintf('<text x="%s" y="%s" class="d" text-anchor="middle">8 tracks</text>', r0($gx + $gw / 2), $y + 79));
}
$y += 106;
# tracks of a sequence
my $mark = scalar @out;
o(''); o('');
o(sprintf('<text x="%s" y="%s" class="b">Each sequence</text>', $x0 + 14, $y + 21));
o(sprintf('<text x="%s" y="%s" class="d">1..64 steps (up to 4 bars of 16 steps), recorded from the keyboard</text>', $x0 + 14, $y + 40));
my $yb = chips($x0 + 14, $y + 50, ['Tracks 1-3: notes, up to 16 per step', 'Track 4: Pitch Bend', 'Tracks 5-8: CCs'], $SEQ, $xm - 14);
my $th = $yb + 12 - $y;
$out[$mark]     = sprintf('<rect x="%s" y="%s" width="%s" height="%s" rx="6" class="sub"/>', $x0, $y, $MW - 28, $th);
$out[$mark + 1] = sprintf('<rect x="%s" y="%s" width="4" height="%s" rx="2" fill="%s"/>', $x0, $y, $th, $SEQ);
$y += $th + 10;
# patterns
card($x0, $y, $MW - 28, 70, $SEQ, 'Patterns', '64 patterns per sequence, switched while the sequencer is playing',
     'copy, paste, clear and undo');
$y += 80;
# effects, in the order of the MIDIbox SEQ V4 engine (Echo is applied when the notes are scheduled)
o(sprintf('<rect x="%s" y="%s" width="%s" height="96" rx="6" class="sub"/>', $x0, $y, $MW - 28));
o(sprintf('<rect x="%s" y="%s" width="4" height="96" rx="2" fill="%s"/>', $x0, $y, $FX));
o(sprintf('<text x="%s" y="%s" class="b">Effects per sequence</text>', $x0 + 14, $y + 21));
o(sprintf('<text x="%s" y="%s" class="d">one button each, in this order</text>', $x0 + 166, $y + 21));
my @fx = ('Progression', 'Humanize', 'LFO', 'Groove', 'Force-to-Scale', 'Echo');
my ($x, $yy) = ($x0 + 14, $y + 32);
for my $i (0 .. $#fx) {
  my $w = chip_w($fx[$i]);
  if ($x + $w > $xm - 14) { $x = $x0 + 14; $yy += 30; }
  chip($x, $yy, $fx[$i], $FX);
  $x += $w;
  if ($i < $#fx) {
    o(sprintf('<text x="%s" y="%s" class="a" text-anchor="middle">%s</text>', $x + 9, $yy + 16, "\x{2192}"));
    $x += 18;
  }
}
my @cards_out = (
  ['Synths via MIDI', 116, 'notes via MIDI OUT and', 'USB, optionally OSC', 'over Ethernet; a synth', 'can run in "local off" mode'],
  ['Drum machines', 98, 'MIDI clock master,', 'synchronized with the', 'sequencer'],
  ['Computer / DAW', 98, 'USB MIDI: notes and', 'clock, the PC is not', 'needed to play'],
  ['MIDIbox SEQ V4', 116, 'same session format:', 'exchange patterns, or', 'play back sequences', 'which were made on V4'],
);
my $rend = $TOP + 44;
$rend += $_->[1] + 10 for @cards_out;
my $COLH = $y + 96 + 14;
$COLH = $lend + 4 if $lend + 4 > $COLH;
$COLH = $rend + 4 if $rend + 4 > $COLH;
$COLH -= $TOP;
set_height($mband, $COLH);
set_height($lband, $COLH);

# ---------------------------------------------------------------- outputs (right)
band($RX, $TOP, $RW, $COLH, $OUT, 'Your setup');
$y = $TOP + 44;
for my $c (@cards_out) {
  my ($t, $h, @lines) = @$c;
  card($RX + 14, $y, $RW - 28, $h, $OUT, $t, @lines);
  $y += $h + 10;
}

arrow($LX + $LW + 2, $MX - 2, $TOP + int($COLH / 2), $IN);
arrow($MX + $MW + 2, $RX - 2, $TOP + int($COLH / 2), $OUT);

# ---------------------------------------------------------------- storage
$y = $TOP + $COLH + 14;
band(0, $y, $W, 96, $STO, 'SD card');
o(sprintf('<text x="20" y="%s" class="d">Sessions with the patterns of both sequences and the hardware setup. The SD card can be swapped while the</text>', $y + 50));
o(sprintf('<text x="20" y="%s" class="d">sequencer is running, e.g. to get more patterns.</text>', $y + 68));
$y += 110;

# ---------------------------------------------------------------- hardware
o(qq{<rect x="0" y="$y" width="$W" height="64" rx="8" fill="#5d6b78"/>});
o(sprintf('<text x="20" y="%s" class="t w">Hardware</text>', $y + 26));
o(sprintf('<text x="20" y="%s" class="d w">MIOS32 core modules</text>', $y + 47));
my @hw = (['MBHP_CORE_LPC17', 'LPC1769, the original'], ['MBHP_CORE_STM32F4', 'STM32F407'], ['MBHP_CORE_STM32', 'STM32F103']);
for my $i (0 .. $#hw) {
  my $hx = 230 + $i * 245;
  o(sprintf('<text x="%s" y="%s" class="c w b">%s</text>', $hx, $y + 28, e($hw[$i][0])));
  o(sprintf('<text x="%s" y="%s" class="c w">%s</text>', $hx, $y + 46, e($hw[$i][1])));
}
my $H = $y + 64;

my @svg = (
  qq{<svg viewBox="0 0 $W $H" width="$W" height="$H" role="img" aria-labelledby="seql-title seql-desc" xmlns="http://www.w3.org/2000/svg">},
  '<title id="seql-title">MIDIbox SEQ V4 Lite from the user point of view</title>',
  '<desc id="seql-desc">Left: what you control the sequencer with (front panel with 48 buttons and 64 LEDs, MIDI keyboard, clock, remote control). '
  . 'Middle: 2 sequences of 8 tracks which play at the same time (notes, pitch bend, CCs), 64 patterns per sequence and the effects. '
  . 'Right: what it plays (synths via MIDI, drum machines, computer) and the exchange with MIDIbox SEQ V4. '
  . 'Bottom: sessions on SD card and the supported MIOS32 core modules.</desc>',
  @out, '</svg>');
my $block = "<div class=\"arch\">\n" . join("\n", @svg) . "\n</div>";

if (@ARGV && $ARGV[0] eq '--update') {
  my $md = $ARGV[1];
  if (!defined $md) {
    my $mios8 = $ENV{MIOS8_PATH};
    if (!$mios8) {
      # this file: <mios32>/apps/sequencers/midibox_seq_v4_lite/.claude/skills/seq-lite-overview/
      my $root = abs_path(File::Spec->catdir(dirname(abs_path($0)), ('..') x 6));
      $mios8 = File::Spec->catdir(dirname($root), 'mios8');
    }
    $md = File::Spec->catfile($mios8, 'ucapps', 'midibox_seq_lite.md');
  }
  open(my $fh, '<:encoding(UTF-8)', $md) or die "can't read $md: $!\n";
  my $s = do { local $/; <$fh> };
  close($fh);
  my $i = index($s, '<div class="arch">');
  die "no <div class=\"arch\"> block in $md\n" if $i < 0;
  my $j = index($s, '</div>', index($s, '</svg>', $i)) + length('</div>');
  $s = substr($s, 0, $i) . $block . substr($s, $j);
  open($fh, '>:encoding(UTF-8)', $md) or die "can't write $md: $!\n";
  print $fh $s;
  close($fh);
  print "updated $md\n";
} else {
  print "$block\n";
}
