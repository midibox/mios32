#!/usr/bin/perl -w
###############################################################################
# memusage.pl: reports flash and RAM consumption of a MIOS32 application
#
# Usage:
#    memusage.pl <project.elf> <project.bin> <linker-script.ld>
#
# Output (one line, space separated key=value pairs, sizes in bytes):
#    flash_used flash_total ram_used ram_total [ram2_name ram2_used ram2_total]
#
# - flash_used:  size of the binary image (it starts at the beginning of
#                flash and includes the MIOS32 bootloader)
# - flash_total: sum of all FLASH* regions of the linker script
# - ram_used:    __ram_end - origin of the RAM region; this includes .data,
#                .bss, the FreeRTOS heap (static ucHeap[]) and the
#                _Minimum_Stack_Size reserve
# - ram2_*:      secondary RAM region if used by the linker script
#                (CCMRAM on STM32F4, RAMAHB on LPC17)
#
# Uses $MIOS32_GCC_PREFIX-nm (default: arm-none-eabi-nm)
###############################################################################

use strict;

die "SYNTAX: memusage.pl <project.elf> <project.bin> <linker-script.ld>\n" if @ARGV != 3;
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

###############################################################################
# get symbols from ELF file
###############################################################################
my %sym;
open(my $nm, "-|", "$prefix-nm", $elf) or die "ERROR: can't run $prefix-nm\n";
while( <$nm> ) {
  $sym{$2} = hex($1) if /^([0-9a-fA-F]+)\s+\S\s+(\S+)$/;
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
foreach my $r (sort keys %ram2) {
  next unless exists $region{$r} && exists $sym{$ram2{$r}};
  my ($org, $len) = @{$region{$r}};
  $out .= sprintf(" ram2_name=%s ram2_used=%d ram2_total=%d", $r, $sym{$ram2{$r}} - $org, $len);
}

print "$out\n";
