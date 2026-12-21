#!/usr/bin/env perl
# Generates the MIDIO128 V3 application overview (inline SVG, user point of view) for the page
# https://www.ucapps.de/midio128.html, whose source is ucapps/midio128.md in the mios8 repository.
# Style: the architecture diagrams of ucapps/mios32_c.md and ucapps/midibox_ng.md (CSS classes ".arch ...").
#
#   perl midio128_overview.pl                     print the <div class="arch"> block
#   perl midio128_overview.pl --update [<file>]   replace the block in <file>; default:
#                                                 $MIOS8_PATH/ucapps/midio128.md, else ../mios8/ucapps/midio128.md
#                                                 next to this mios32 repository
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
my ($LX, $LW) = (0, 222);      # inputs
my ($MX, $MW) = (252, 456);    # MIDIO128
my ($RX, $RW) = (738, 222);    # outputs
my $TOP = 0;

# ---------------------------------------------------------------- inputs (left)
my $lband = scalar @out;
band($LX, $TOP, $LW, 0, $IN, 'What you play');
my @cards_in = (
  ['Buttons and switches', 'up to 128 inputs at 4 DINX4', 'modules, e.g. organ stops,', 'pedals or switches'],
  ['Keyboards', 'up to 16 scan matrices', '(8x8) for up to 1024 keys,', 'e.g. organ manuals'],
  ['Pots and faders', 'up to 6 at the core module,', 'up to 128 at two AINSER64', 'modules, e.g. expression', 'pedals and drawbars'],
  ['MIDI from your gear', 'MIDI IN 1..4, USB, OSC:', 'events from a DAW, a', 'sequencer or a MIDI file', 'switch the outputs'],
);
my $y = $TOP + 44;
for my $c (@cards_in) {
  my ($t, @lines) = @$c;
  $y = box($LX + 14, $y, $LW - 28, $IN, $t, \@lines) + 10;
}
my $lh = $y - $TOP + 4;

# ---------------------------------------------------------------- MIDIO128 (middle)
my $mband = scalar @out;
band($MX, $TOP, $MW, 0, $NG, 'MIDIO128 V3', 'all settings are stored in a patch');
my ($x0, $mw) = ($MX + 14, $MW - 28);
$y = $TOP + 44;
$y = box($x0, $y, $mw, $NG, 'Inputs send MIDI events',
         ['each DIN pin has its own On and Off event (e.g. Note,', 'CC, Program Change) and its own MIDI ports;',
          'pots send their value with a configurable event'],
         ['Normal', 'On only', 'Toggle', 'USB 1..4', 'MIDI 1..4', 'OSC 1..4']) + 10;
$y = box($x0, $y, $mw, $NG, 'Scan matrices',
         ['Norm: notes on one MIDI channel from a base note;', 'Map: an individual note and channel for each key']) + 10;
$y = box($x0, $y, $mw, $NG, 'MIDI events switch outputs',
         ['each DOUT pin listens to an event on selected ports:', 'values below 0x40 switch it off, from 0x40 on']) + 10;
$y = box($x0, $y, $mw, $META, 'MIDI file player and recorder',
         ['plays the MIDI files of the SD card (all, loop or', 'single), records what you play into a new file;',
          'MIDI clock: master, slave, auto or locked tempo']) + 10;
$y = box($x0, $y, $mw, $META, 'MIDI tools', [],
         ['MIDI router (16 nodes)', 'USB/MIDI interface', 'OSC/MIDI interface', 'MIDI monitor', 'MIOS Terminal']) + 10;
my $mh = $y - $TOP + 4;

# ---------------------------------------------------------------- outputs (right)
my $rband = scalar @out;
band($RX, $TOP, $RW, 0, $OUT, 'What you control');
my @cards_out = (
  ['MIDI to your gear', 'MIDI OUT 1..4, USB-MIDI', '(4 ports): synths, sound', 'modules, organ expanders,', 'your DAW'],
  ['LEDs and relays', 'up to 128 outputs at 4', 'DOUTX4 modules: LEDs,', 'lamps, reed relays, e.g.', 'for organ pipes'],
  ['Apps via OSC', 'Ethernet with DHCP: iPad', 'and computer apps such as', 'TouchOSC or Pianist Pro'],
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
o(sprintf('<text x="20" y="%s" class="d">.MIO patches in CSV format (edit them in a spreadsheet such as Excel or OpenOffice) and .MID files:</text>', $y + 50));
o(sprintf('<text x="20" y="%s" class="d">accessed with the file browser of MIOS Studio via USB MIDI, or as USB drive with the integrated card reader.</text>', $y + 68));
$y += 110;

# ---------------------------------------------------------------- hardware
o(qq{<rect x="0" y="$y" width="$W" height="64" rx="8" fill="#5d6b78"/>});
o(sprintf('<text x="20" y="%s" class="t w">Hardware</text>', $y + 26));
o(sprintf('<text x="20" y="%s" class="d w">MIOS32 core modules</text>', $y + 47));
my @hw = (['MBHP_CORE_STM32F4', 'STM32F407, recommended'], ['MBHP_CORE_LPC17', 'LPC1769, Ethernet for OSC'],
          ['Control Surface (optional)', '2x20 LCD, 6 buttons, encoder']);
for my $i (0 .. $#hw) {
  my $hx = 230 + $i * 245;
  o(sprintf('<text x="%s" y="%s" class="c w b">%s</text>', $hx, $y + 28, e($hw[$i][0])));
  o(sprintf('<text x="%s" y="%s" class="c w">%s</text>', $hx, $y + 46, e($hw[$i][1])));
}
my $H = $y + 64;

my @svg = (
  qq{<svg viewBox="0 0 $W $H" width="$W" height="$H" role="img" aria-labelledby="midio-title midio-desc" xmlns="http://www.w3.org/2000/svg">},
  '<title id="midio-title">MIDIO128 V3 from the user point of view</title>',
  '<desc id="midio-desc">Left: what you play (buttons and switches, keyboards via scan matrices, pots and faders, incoming MIDI). '
  . 'Middle: MIDIO128 V3 with the MIDI events of the inputs, the scan matrices, the outputs switched by MIDI events, '
  . 'the MIDI file player and recorder, and MIDI tools such as the MIDI router. '
  . 'Right: what it controls (MIDI ports, LEDs and relays, apps via OSC). '
  . 'Bottom: patches and MIDI files on SD card, and the hardware.</desc>',
  @out, '</svg>');
my $block = "<div class=\"arch\">\n" . join("\n", @svg) . "\n</div>";

if (@ARGV && $ARGV[0] eq '--update') {
  my $md = $ARGV[1];
  if (!defined $md) {
    my $mios8 = $ENV{MIOS8_PATH};
    if (!$mios8) {
      # this file: <mios32>/apps/controllers/midio128_v3/.claude/skills/midio128-overview/
      my $root = abs_path(File::Spec->catdir(dirname(abs_path($0)), ('..') x 6));
      $mios8 = File::Spec->catdir(dirname($root), 'mios8');
    }
    $md = File::Spec->catfile($mios8, 'ucapps', 'midio128.md');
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
