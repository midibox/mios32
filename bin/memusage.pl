#!/usr/bin/perl -w
###############################################################################
# memusage.pl: reports flash and RAM consumption of a MIOS32 application
#
# Usage:
#    memusage.pl [--human] [--top <n>] <project.elf> <project.bin> <linker-script.ld>
#
#    --human    readable report with free memory, the sections of each memory
#               region and the FreeRTOS heap
#    --top <n>  additionally lists the <n> largest symbols of each memory
#               region (implies --human)
#
# Default output (one line, space separated key=value pairs, sizes in bytes):
#    flash_used flash_total ram_used ram_total [ram2_name ram2_used ram2_total]
#    [heap_size] [msp_reserve]
#
# - flash_used:  size of the binary image (it starts at the beginning of
#                flash and includes the MIOS32 bootloader)
# - flash_total: sum of all FLASH* regions of the linker script
# - ram_used:    __ram_end - origin of the RAM region; this includes .data,
#                .bss, the FreeRTOS heap (static ucHeap[]) and the
#                _Minimum_Stack_Size reserve
# - ram2_*:      secondary RAM region if used by the linker script
#                (CCMRAM on STM32F4, RAMAHB on LPC17)
# - heap_size:   size of the FreeRTOS heap ucHeap[] (configTOTAL_HEAP_SIZE),
#                part of ram_used or ram2_used (RAMAHB on LPC17)
# - msp_reserve: _Minimum_Stack_Size, the minimum free RAM for the main stack
#                (used by main() and interrupts), part of ram_used
#
# Uses $MIOS32_GCC_PREFIX-nm and -size (default: arm-none-eabi)
###############################################################################

use strict;
use Getopt::Long;

my $human = 0;
my $top = 0;
GetOptions("human" => \$human, "top=i" => \$top) && @ARGV == 3
  or die "SYNTAX: memusage.pl [--human] [--top <n>] <project.elf> <project.bin> <linker-script.ld>\n";
$human = 1 if $top > 0;
my ($elf, $bin, $ld) = @ARGV;

my $prefix = $ENV{MIOS32_GCC_PREFIX} || "arm-none-eabi";

sub num { my $v = shift; return ($v =~ /^0x/i) ? hex($v) : $v; }

###############################################################################
# parse MEMORY regions of the linker script
###############################################################################
my %region; # name -> [origin, length]
open(my $fh, "<", $ld) or die "ERROR: can't open $ld\n";
my $in_mem = 0;
while( <$fh> ) {
  s/\/\*.*?\*\///g; # remove comments
  $in_mem = 1 if /^\s*MEMORY\b/;
  next unless $in_mem;
  last if /^\s*}/;
  if( /^\s*(\w+)\s*\([^)]*\)\s*:\s*ORIGIN\s*=\s*(0x[0-9a-fA-F]+|\d+)\s*,\s*LENGTH\s*=\s*(0x[0-9a-fA-F]+|\d+)\s*([KM]?)/ ) {
    my ($name, $org, $len, $unit) = ($1, num($2), num($3), $4);
    $len *= 1024 if $unit eq 'K';
    $len *= 1024*1024 if $unit eq 'M';
    $region{$name} = [$org, $len];
  }
}
close($fh);

die "ERROR: no RAM region found in $ld\n" unless exists $region{RAM};

# returns the name of the memory region of an address
sub region_of {
  my $addr = shift;
  foreach my $r (sort keys %region) {
    my ($org, $len) = @{$region{$r}};
    return $r if $addr >= $org && $addr < $org + $len;
  }
  return undef;
}

###############################################################################
# get symbols from ELF file
###############################################################################
my %sym;      # name -> address
my %sym_size; # name -> size (if known)
my @objects;  # [name, address, size, type] of data and code symbols
open(my $nm, "-|", "$prefix-nm", "-S", $elf) or die "ERROR: can't run $prefix-nm\n";
while( <$nm> ) {
  next unless /^([0-9a-fA-F]+)\s+(?:([0-9a-fA-F]+)\s+)?(\S)\s+(\S+)$/;
  my ($addr, $size, $type, $name) = (hex($1), defined($2) ? hex($2) : undef, $3, $4);
  $sym{$name} = $addr;
  next unless defined $size;
  $sym_size{$name} = $size;
  push @objects, [$name, $addr, $size, $type] if $type =~ /^[tTrRdDbB]$/ && $size > 0;
}
close($nm);

die "ERROR: symbol __ram_end not found in $elf\n" unless exists $sym{__ram_end};

###############################################################################
# calculate
###############################################################################
my $flash_total = 0;
foreach my $r (keys %region) {
  $flash_total += $region{$r}[1] if $r =~ /^FLASH(_SECTOR\d+)?$/;
}
my $flash_used = -s $bin;
die "ERROR: can't read $bin\n" unless defined $flash_used;

my ($ram_org, $ram_len) = @{$region{RAM}};
my $ram_used = $sym{__ram_end} - $ram_org;

my $out = sprintf("flash_used=%d flash_total=%d ram_used=%d ram_total=%d",
                  $flash_used, $flash_total, $ram_used, $ram_len);

# secondary RAM regions and their end symbols
my %ram2 = ( CCMRAM => '__ram_end_ccm', RAMAHB => '__ram_end_ahb' );
my @ram2_used; # [name, used, total]
foreach my $r (sort keys %ram2) {
  next unless exists $region{$r} && exists $sym{$ram2{$r}};
  my ($org, $len) = @{$region{$r}};
  push @ram2_used, [$r, $sym{$ram2{$r}} - $org, $len];
  $out .= sprintf(" ram2_name=%s ram2_used=%d ram2_total=%d", $r, $sym{$ram2{$r}} - $org, $len);
}

# FreeRTOS heap and main stack reserve
my $heap_size = $sym_size{ucHeap};
my $msp_reserve = $sym{_Minimum_Stack_Size};
$out .= sprintf(" heap_size=%d", $heap_size) if defined $heap_size;
$out .= sprintf(" msp_reserve=%d", $msp_reserve) if defined $msp_reserve;

if( !$human ) {
  print "$out\n";
  exit 0;
}

###############################################################################
# human readable report
###############################################################################
sub kb { return sprintf("%.1fK", $_[0] / 1024); }
sub pct { return $_[1] ? sprintf("%5.1f%%", 100 * $_[0] / $_[1]) : "-"; }

printf "%-8s %10s %10s %10s %7s\n", "Region", "used", "total", "free", "use";
printf "%-8s %10s %10s %10s %7s\n", "FLASH", kb($flash_used), kb($flash_total), kb($flash_total - $flash_used), pct($flash_used, $flash_total);
printf "%-8s %10s %10s %10s %7s\n", "RAM", kb($ram_used), kb($ram_len), kb($ram_len - $ram_used), pct($ram_used, $ram_len);
foreach (@ram2_used) {
  my ($r, $used, $total) = @$_;
  printf "%-8s %10s %10s %10s %7s\n", $r, kb($used), kb($total), kb($total - $used), pct($used, $total);
}
print "\n";

# allocated sections per memory region
my %sections; # region -> [[name, size], ...]
open(my $sz, "-|", "$prefix-size", "-A", $elf) or die "ERROR: can't run $prefix-size\n";
while( <$sz> ) {
  next unless /^(\.\S+)\s+(\d+)\s+(\d+)$/;
  my ($name, $size, $addr) = ($1, $2, $3);
  next if $size == 0 || $addr == 0 && $name !~ /^\.isr_vector/;
  my $r = region_of($addr);
  push @{$sections{$r}}, [$name, $size] if defined $r;
}
close($sz);

print "Sections:\n";
foreach my $r (sort keys %sections) {
  foreach (@{$sections{$r}}) {
    printf "  %-14s %-24s %10d\n", $r, $_->[0], $_->[1];
  }
}
print "\n";

if( defined $heap_size ) {
  my $r = region_of($sym{ucHeap}) || "?";
  printf "FreeRTOS heap (ucHeap):      %8d bytes in %s (contains the task stacks)\n", $heap_size, $r;
}
if( defined $msp_reserve ) {
  printf "Main stack reserve (MSP):    %8d bytes (_Minimum_Stack_Size), all free RAM above __ram_end is usable\n", $msp_reserve;
}

if( $top > 0 ) {
  my %by_region;
  foreach (@objects) {
    my $r = region_of($_->[1]);
    push @{$by_region{$r}}, $_ if defined $r;
  }

  foreach my $r (sort keys %by_region) {
    my @list = sort { $b->[2] <=> $a->[2] || $a->[0] cmp $b->[0] } @{$by_region{$r}};
    splice(@list, $top) if @list > $top;
    print "\nLargest symbols in $r:\n";
    foreach (@list) {
      printf "  %8d %s %s\n", $_->[2], $_->[3], $_->[0];
    }
  }
}
