#!/usr/bin/env perl
# Generates the MIDIbox NG application overview (inline SVG, user point of view) for the page
# https://www.ucapps.de/midibox_ng.html, whose source is ucapps/midibox_ng.md in the mios8 repository.
# Style: the architecture diagrams of ucapps/mios32_c.md and ucapps/midibox_seq.md (CSS classes ".arch ...").
#
#   perl ng_overview.pl                     print the <div class="arch"> block
#   perl ng_overview.pl --update [<file>]   replace the block in <file>; default:
#                                           $MIOS8_PATH/ucapps/midibox_ng.md, else ../mios8/ucapps/midibox_ng.md
#                                           next to this mios32 repository
use strict;
use warnings;
use utf8;
use File::Basename qw(dirname);
use File::Spec;
use Cwd qw(abs_path);
binmode(STDOUT, ':encoding(UTF-8)');

my $W  = 960;
my $CW = 7.25;    # width of a monospace character (12px)
my ($IN, $NG, $META, $OUT, $STO) = ('#1d6f9a', '#9bb21e', '#8a5cb8', '#a5793a', '#13958f');
my @out;

sub e { my $s = shift; $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; return $s; }
sub o { push @out, shift; }
sub r0 { return sprintf('%.0f', shift); }

sub band {
  my ($x, $y, $w, $h, $col, $title, $note) = @_;
  o(qq{<rect x="$x" y="$y" width="$w" height="$h" rx="8" class="band"/>});
  o(qq{<rect x="$x" y="$y" width="6" height="$h" rx="3" fill="$col"/>});
  o(sprintf('<text x="%s" y="%s" class="t">%s</text>', $x + 20, $y + 26, e($title)));
  if (defined $note) {
    o(sprintf('<text x="%s" y="%s" class="d">%s</text>', $x + 20 + r0(length($title) * 9.6) + 12, $y + 26, e($note)));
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

# box with title, text lines and optional chips below; the height follows the content
sub box {
  my ($x, $y, $w, $col, $title, $lines, $chips, $chipcol) = @_;
  my $mark = scalar @out;
  o(''); o('');
  o(sprintf('<text x="%s" y="%s" class="b">%s</text>', $x + 14, $y + 21, e($title)));
  my $yb = $y + 21;
  for my $l (@$lines) {
    $yb += 18;
    o(sprintf('<text x="%s" y="%s" class="d">%s</text>', $x + 14, $yb, e($l)));
  }
  if ($chips && @$chips) {
    $yb = chips($x + 14, $yb + 10, $chips, $chipcol // $col, $x + $w - 14);
    $yb += 2;
  }
  my $h = $yb + 12 - $y;
  $out[$mark]     = sprintf('<rect x="%s" y="%s" width="%s" height="%s" rx="6" class="sub"/>', $x, $y, $w, $h);
  $out[$mark + 1] = sprintf('<rect x="%s" y="%s" width="4" height="%s" rx="2" fill="%s"/>', $x, $y, $h, $col);
  return $y + $h;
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
my ($LX, $LW) = (0, 222);      # control elements
my ($MX, $MW) = (252, 456);    # MIDIbox NG
my ($RX, $RW) = (738, 222);    # feedback and outputs
my $TOP = 0;

# ---------------------------------------------------------------- inputs (left)
my $lband = scalar @out;
band($LX, $TOP, $LW, 0, $IN, 'What you touch');
my @cards_in = (
  ['Buttons', 'up to 256 buttons at DIN', 'modules, up to 8 button', 'matrices: 2048 buttons'],
  ['Rotary encoders', 'up to 128 encoders,', 'detented or non-detented'],
  ['Pots and faders', 'up to 128 pots/faders', '(AINSER64/AINSER8), up to', '32 touch sensitive', 'motorfaders (MF_NG)'],
  ['Keyboards', 'up to 2 velocity sensitive', 'keyboards like MIDIbox KB'],
  ['MIDI from your gear', 'MIDI IN 1..4, USB, OSC:', 'values sent by the DAW', 'or a synth update LEDs,', 'displays and motorfaders'],
);
my $y = $TOP + 44;
for my $c (@cards_in) {
  my ($t, @lines) = @$c;
  $y = box($LX + 14, $y, $LW - 28, $IN, $t, \@lines) + 10;
}
my $lh = $y - $TOP + 4;

# ---------------------------------------------------------------- MIDIbox NG (middle)
my $mband = scalar @out;
band($MX, $TOP, $MW, 0, $NG, 'MIDIbox NG', 'everything is configured in text files');
my ($x0, $mw) = ($MX + 14, $MW - 28);
$y = $TOP + 44;
$y = box($x0, $y, $mw, $NG, 'Events (.NGC configuration)',
         ['each control element is an event: which MIDI message', 'it sends and receives, value range, ports, label'],
         ['Note', 'CC', 'Program Change', 'Aftertouch', 'Pitch Bend', 'NRPN (14 bit)', 'SysEx streams', 'Meta']) + 10;
$y = box($x0, $y, $mw, $NG, 'Banks, radio groups and chains',
         ['all control elements can be banked to multiply the', 'MIDI parameters; radio groups combine buttons and',
          'LEDs; one element can trigger multiple actions']) + 10;
$y = box($x0, $y, $mw, $META, 'Meta functions for buttons and scripts', [],
         ['Bank', 'Snapshot', 'MIDI Learn', 'Run script', 'MIDI clock', 'CV transpose', 'RGB LEDs', 'Fast encoder', 'Control Surface']) + 10;
$y = box($x0, $y, $mw, $META, 'Scripts (.NGR)',
         ['IF/ELSE conditions, send MIDI and SysEx, set values,', 'print to LCDs, delays; sections are started by',
          'buttons or other events']) + 10;
$y = box($x0, $y, $mw, $NG, 'Snapshots and MIDI tools',
         ['128 snapshots store, restore and dump all values', '(e.g. as synth programmer with patch storage);',
          'MIDI router with 16 nodes, MIDI monitor, MIDI learn,', 'MIDI clock master with tempo and divider']) + 10;
my $mh = $y - $TOP + 4;

# ---------------------------------------------------------------- outputs (right)
my $rband = scalar @out;
band($RX, $TOP, $RW, 0, $OUT, 'What you see and play');
my @cards_out = (
  ['MIDI to your gear', 'MIDI OUT 1..4, USB-MIDI,', 'IIC MIDI, OSC (Ethernet):', 'synths, DAW, other cores'],
  ['LEDs', 'up to 256 LEDs with 16', 'brightness levels, LED', 'matrices: 2048 LEDs, Duo', 'and RGB LEDs, LED rings,', '7-segment digits'],
  ['RGB LED strips', 'up to 64 WS2812 LEDs'],
  ['Displays', 'up to 64 character or', 'graphical LCDs, values', 'with names (.NGL labels)'],
  ['Motorfaders', 'follow the received values'],
  ['Analog gear', 'up to 32 CV outputs and', 'gates (AOUT modules)'],
);
$y = $TOP + 44;
for my $c (@cards_out) {
  my ($t, @lines) = @$c;
  $y = box($RX + 14, $y, $RW - 28, $OUT, $t, \@lines) + 10;
}
my $rh = $y - $TOP + 4;

my $COLH = $lh;
$COLH = $mh if $mh > $COLH;
$COLH = $rh if $rh > $COLH;
set_height($lband, $COLH);
set_height($mband, $COLH);
set_height($rband, $COLH);

arrow($LX + $LW + 2, $MX - 2, $TOP + int($COLH / 2), $IN);
arrow($MX + $MW + 2, $RX - 2, $TOP + int($COLH / 2), $OUT);

# ---------------------------------------------------------------- storage
$y = $TOP + $COLH + 14;
band(0, $y, $W, 96, $STO, 'SD card');
o(sprintf('<text x="20" y="%s" class="d">.NGC configuration, .NGL labels, .NGR scripts, .NGS snapshots, .NGK keyboard calibration: edit them with the</text>', $y + 50));
o(sprintf('<text x="20" y="%s" class="d">file browser of MIOS Studio, and switch between complete setups by loading another configuration.</text>', $y + 68));
$y += 110;

# ---------------------------------------------------------------- hardware
o(qq{<rect x="0" y="$y" width="$W" height="64" rx="8" fill="#5d6b78"/>});
o(sprintf('<text x="20" y="%s" class="t w">Hardware</text>', $y + 26));
o(sprintf('<text x="20" y="%s" class="d w">MIOS32 core modules</text>', $y + 47));
my @hw = (['MBHP_CORE_STM32F4', 'STM32F407, recommended'], ['MBHP_CORE_LPC17', 'LPC1769, Ethernet on board'],
          ['MBHP_CORE_STM32', 'STM32F103']);
for my $i (0 .. $#hw) {
  my $hx = 230 + $i * 245;
  o(sprintf('<text x="%s" y="%s" class="c w b">%s</text>', $hx, $y + 28, e($hw[$i][0])));
  o(sprintf('<text x="%s" y="%s" class="c w">%s</text>', $hx, $y + 46, e($hw[$i][1])));
}
my $H = $y + 64;

my @svg = (
  qq{<svg viewBox="0 0 $W $H" width="$W" height="$H" role="img" aria-labelledby="ng-title ng-desc" xmlns="http://www.w3.org/2000/svg">},
  '<title id="ng-title">MIDIbox NG from the user point of view</title>',
  '<desc id="ng-desc">Left: the control elements (buttons, encoders, pots, faders and motorfaders, keyboards) and incoming MIDI. '
  . 'Middle: MIDIbox NG with the events of the .NGC configuration, banks, radio groups, meta functions, scripts, snapshots and MIDI tools. '
  . 'Right: what it controls (MIDI ports, LEDs, RGB LED strips, displays, motorfaders, CV outputs). '
  . 'Bottom: configuration files on SD card and the supported MIOS32 core modules.</desc>',
  @out, '</svg>');
my $block = "<div class=\"arch\">\n" . join("\n", @svg) . "\n</div>";

if (@ARGV && $ARGV[0] eq '--update') {
  my $md = $ARGV[1];
  if (!defined $md) {
    my $mios8 = $ENV{MIOS8_PATH};
    if (!$mios8) {
      # this file: <mios32>/apps/controllers/midibox_ng_v1/.claude/skills/ng-overview/
      my $root = abs_path(File::Spec->catdir(dirname(abs_path($0)), ('..') x 6));
      $mios8 = File::Spec->catdir(dirname($root), 'mios8');
    }
    $md = File::Spec->catfile($mios8, 'ucapps', 'midibox_ng.md');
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
