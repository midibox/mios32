#!/usr/bin/perl -w
# avstack.pl: AVR stack checker
# Copyright (C) 2013 Daniel Beer <dlbeer@gmail.com>
#
# Permission to use, copy, modify, and/or distribute this software for
# any purpose with or without fee is hereby granted, provided that the
# above copyright notice and this permission notice appear in all
# copies.
#
# THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL
# WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED
# WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE
# AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL
# DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR
# PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER
# TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
# PERFORMANCE OF THIS SOFTWARE.
#
# Usage
# -----
#
# This script requires that you compile your code with -fstack-usage.
# This results in GCC generating a .su file for each .o file. Once you
# have these, do:
#
#    ./avstack.pl <object files>
#
# This will disassemble .o files to construct a call graph, and read
# frame size information from .su. The call graph is traced to find, for
# each function:
#
#    - Call height: the maximum call height of any callee, plus 1
#      (defined to be 1 for any function which has no callees).
#
#    - Inherited frame: the maximum *inherited* frame of any callee, plus
#      the GCC-calculated frame size of the function in question.
#
# Using these two pieces of information, we calculate a cost (estimated
# peak stack usage) for calling the function. Functions are then listed
# on stdout in decreasing order of cost.
#
# Functions which are recursive are marked with an 'R' to the left of
# them. Their cost is calculated for a single level of recursion.
#
# The peak stack usage of your entire program can usually be estimated
# as the stack cost of "main", plus the maximum stack cost of any
# interrupt handler which might execute.
#
###############################################################################
#
# This is a modified version for MIOS32 (ARM Cortex-M, GCC)
#
# SYNTAX: avstack.pl [options] [<build-dir> | <object files>]
#
#   <build-dir>             all .o files below this directory are analysed
#                           (default: ./project_build)
#   --calls <file>          additional call edges, one "caller callee" pair
#                           per line ('#' starts a comment). Use it for calls
#                           via function pointers, which are invisible in the
#                           object code (MIOS32 hooks, UI callbacks, ...).
#                           A name matches all functions of this name, e.g.
#                           "SEQ_UI_Button_Handler Button_Handler" connects
#                           to the static Button_Handler of every file.
#                           A line "!func" treats func as leaf: its callees
#                           are ignored, e.g. for fatal error paths such as
#                           vApplicationMallocFailedHook which never return.
#                           The option can be given multiple times.
#   --path <func>           print the call path with the highest stack cost
#                           starting at this function (repeatable)
#   --unresolved-cost <n>   assumed stack cost of functions without object
#                           code in the build, e.g. newlib functions such as
#                           sprintf (default: 0)
#
# Changes compared to the original version:
# - uses MIOS32_GCC_PREFIX to select the toolchain (default: arm-none-eabi)
# - searches for all .o files in ./project_build or the given directory
# - only regular files ending with ".o" are taken (directories such as
#   modules/blm_cheapo matched the old pattern /.o$/ and aborted the scan)
# - tail calls (b.w to another function, R_ARM_THM_JUMP24/19) are part of
#   the call graph; the caller's frame is already released at this point
# - calls to static functions are resolved in the caller's file first
# - deterministic results: the call graph is traced in sorted order
#   (recursion handling depended on Perl's random hash order before)
# - Cortex-M interrupt handlers (*_IRQHandler, SysTick/PendSV/SVC_Handler)
#   are reported as worst-case interrupt
#
###############################################################################

use strict;
use File::Find;
use Getopt::Long;

# Configuration: set these as appropriate for your architecture/project.

# TK: for Cortex M
my $prefix = $ENV{MIOS32_GCC_PREFIX} || "arm-none-eabi";
my $objdump = "$prefix-objdump";
my $call_cost = 4;

my @calls_files = ();
my @path_funcs = ();
my $unresolved_cost = 0;
GetOptions("calls=s" => \@calls_files,
           "path=s" => \@path_funcs,
           "unresolved-cost=i" => \$unresolved_cost)
    or die "SYNTAX: avstack.pl [--calls <file>] [--path <func>] [--unresolved-cost <n>] [<build-dir> | <object files>]\n";

# First, we need to read all object and corresponding .su files. We're
# gathering a mapping of functions to callees and functions to frame
# sizes. We're just parsing at this stage -- callee name resolution
# comes later.

my %frame_size;     # "func@file" -> size
my %call_graph;     # "func@file" -> {callee -> "c" (call) or "t" (tail call)}
my %addresses;      # "addr@file" -> "func@file"

my %global_name;    # "func" -> "func@file"
my %ambiguous;      # "func" -> 1
my %nodes_of;       # "func" -> ["func@file", ...]

# TK: get all .o files of the project_build directory (or given directory)
my @files = ();
my @dirs = ();
foreach (@ARGV) {
    if (-d $_) { push @dirs, $_; } else { push @files, $_; }
}
@dirs = ("./project_build") if !@dirs && !@files;
find({wanted => sub { push @files, $File::Find::name if $File::Find::name =~ /\.o$/ && -f $File::Find::name },
      no_chdir => 1}, @dirs) if @dirs;
@files = sort @files;
die "No object files found\n" unless @files;

foreach (@files) {
    # Disassemble this object file to obtain a callees. Sources in the
    # call graph are named "func@file". Targets in the call graph are
    # named either "offset@file" or "funcname". We also keep a list of
    # the addresses and names of each function we encounter.
    my $objfile = $_;
    my $source;

    open(DISASSEMBLY, "$objdump -dr $objfile|") ||
	die "Can't disassemble $objfile";
    while (<DISASSEMBLY>) {
	chomp;

	if (/^([0-9a-fA-F]+) <(.*)>:/) {
	    my $a = $1;
	    my $name = $2;

	    $source = "$name\@$objfile";
	    $call_graph{$source} = {};
	    $ambiguous{$name} = 1 if defined($global_name{$name});
	    $global_name{$name} = "$name\@$objfile";
	    push @{$nodes_of{$name}}, $source;

	    $a =~ s/^0*//;
	    $addresses{"$a\@$objfile"} = "$name\@$objfile";
	}

	# calls (bl) and tail calls (b.w/b<cond>.w to another function)
	if (defined($source) && /: (R_[A-Za-z0-9_]+_(CALL|JUMP24|JUMP19))[ \t]+(.*)/) {
	    my $type = ($2 eq "CALL") ? "c" : "t";
	    my $t = $3;

	    if ($t eq ".text") {
		$t = "\@$objfile";
	    } elsif ($t =~ /^\.text\+0x(.*)$/) {
		$t = "$1\@$objfile";
	    }

	    # a call wins over a tail call to the same target (adds the own frame)
	    $call_graph{$source}->{$t} = $type
		unless ($call_graph{$source}->{$t} || "") eq "c";
	}
    }
    close(DISASSEMBLY);

    # Extract frame sizes from the corresponding .su file.
    if ($objfile =~ /^(.*)\.o$/) {
	my $sufile = "$1.su";

	open(SUFILE, "<$sufile") || die "Can't open $sufile";
	while (<SUFILE>) {
	    $frame_size{"$1\@$objfile"} = $2 + $call_cost
		if /^.*:([^\t ]+)[ \t]+([0-9]+)/;
	}
	close(SUFILE);
    }
}

# Additional call edges for calls via function pointers
my $num_added_calls = 0;
my %leaf;           # "func" -> 1: callees are ignored
foreach my $file (@calls_files) {
    open(CALLS, "<$file") || die "Can't open $file";
    while (<CALLS>) {
	s/#.*//;
	if (/^\s*!(\S+)\s*$/) {
	    $leaf{$1} = 1;
	    next;
	}
	next unless /^\s*(\S+)\s+(\S+)\s*$/;
	my ($caller, $callee) = ($1, $2);
	next unless defined($nodes_of{$caller}) && defined($nodes_of{$callee});
	foreach my $from (@{$nodes_of{$caller}}) {
	    foreach my $to (@{$nodes_of{$callee}}) {
		$call_graph{$from}->{$to} = "c";
		++$num_added_calls;
	    }
	}
    }
    close(CALLS);
}

foreach my $func (sort keys %leaf) {
    next unless defined($nodes_of{$func});
    foreach my $n (@{$nodes_of{$func}}) { $call_graph{$n} = {}; }
}

# In this step, we enumerate each list of callees in the call graph and
# try to resolve the symbols. We omit ones we can't resolve, but keep a
# set of them anyway.

my %unresolved;      # "func" -> number of callers
my %unresolved_of;   # "func@file" -> {"func" -> type}

foreach my $from (sort keys %call_graph) {
    my $callees = $call_graph{$from};
    my %resolved;
    my ($from_file) = ($from =~ /\@(.*)$/);

    foreach my $t (sort keys %$callees) {
	my $type = $callees->{$t};
	my $r;

	if (defined($addresses{$t})) {
	    $r = $addresses{$t};
	} elsif (defined($from_file) && defined($call_graph{"$t\@$from_file"})) {
	    $r = "$t\@$from_file"; # static (or local) function of the same file
	} elsif (defined($global_name{$t})) {
	    $r = $global_name{$t};
	    warn "Ambiguous resolution: $t\n" if defined ($ambiguous{$t});
	} elsif (defined($call_graph{$t})) {
	    $r = $t;
	}

	if (defined($r)) {
	    $resolved{$r} = $type unless ($resolved{$r} || "") eq "c";
	} else {
	    ++$unresolved{$t};
	    $unresolved_of{$from}->{$t} = $type;
	}
    }

    $call_graph{$from} = \%resolved;
}

# Create fake edges and nodes to account for dynamic behaviour.
$call_graph{"INTERRUPT"} = {};

foreach (sort keys %call_graph) {
    $call_graph{"INTERRUPT"}->{$_} = "c"
	if /^__vector_/ || /^[A-Za-z0-9_]+_IRQHandler\@/ || /^(SysTick|PendSV|SVC)_Handler\@/;
}

# Trace the call graph and calculate, for each function:
#
#    - inherited frames: maximum inherited frame of callees, plus own
#      frame size. A tail call doesn't add the own frame, because it has
#      been released before the jump.
#    - height: maximum height of callees, plus one.
#    - recursion: is the function called recursively (including indirect
#      recursion)?

my %has_caller;
my %visited;
my %total_cost;
my %call_depth;
my %worst_callee;   # "func@file" -> callee on the path with the highest cost

sub trace {
    my $f = shift;

    if ($visited{$f}) {
	$visited{$f} = "R" if $visited{$f} eq "?";
	return;
    }

    $visited{$f} = "?";

    my $max_depth = 0;
    my $max_call = 0;
    my $max_tail = 0;
    my $call_t;
    my $tail_t;

    my $targets = $call_graph{$f} || die "Unknown function: $f";
    foreach my $t (sort keys %$targets) {
	$has_caller{$t} = 1;
	trace($t);

	my $is = $total_cost{$t} || 0; # not known yet for recursive calls
	my $d = $call_depth{$t} || 0;

	if ($targets->{$t} eq "c") {
	    ($max_call, $call_t) = ($is, $t) if $is > $max_call;
	} else {
	    ($max_tail, $tail_t) = ($is, $t) if $is > $max_tail;
	}
	$max_depth = $d if $d > $max_depth;
    }

    if (defined($unresolved_of{$f})) {
	foreach my $type (values %{$unresolved_of{$f}}) {
	    if ($type eq "c") {
		$max_call = $unresolved_cost if $unresolved_cost > $max_call;
	    } else {
		$max_tail = $unresolved_cost if $unresolved_cost > $max_tail;
	    }
	}
    }

    my $frame = $frame_size{$f} || 0;
    my $cost = $max_call + $frame;
    $worst_callee{$f} = $call_t;
    if ($max_tail > $cost) {
	$cost = $max_tail;
	$worst_callee{$f} = $tail_t;
    }

    $call_depth{$f} = $max_depth + 1;
    $total_cost{$f} = $cost;
    $visited{$f} = " " if $visited{$f} eq "?";
}

foreach (sort keys %call_graph) { trace $_; }

# Now, print results in a nice table.
printf "  %-30s %8s %8s %8s\n",
    "Func", "Cost", "Frame", "Height";
print "------------------------------------";
print "------------------------------------\n";

my $max_iv = 0;
my $max_iv_name = "-";

foreach (sort { $total_cost{$b} <=> $total_cost{$a} || $a cmp $b } keys %visited) {
    next if $_ eq "INTERRUPT";
    my $name = $_;

    if (/^(.*)@(.*)$/) {
	$name = $1 unless $ambiguous{$1};
    }

    my $tag = $visited{$_};
    my $cost = $total_cost{$_};

    $tag = ">" unless $has_caller{$_};

    if (defined($call_graph{"INTERRUPT"}->{$_}) && $cost > $max_iv) {
	$max_iv = $cost;
	$max_iv_name = $name;
    }

    printf "%s %-30s %8d %8d %8d\n", $tag, $name, $cost,
	$frame_size{$_} || 0, $call_depth{$_};
}

print "\n";

my $main_cost = defined($global_name{"main"}) ? $total_cost{$global_name{"main"}} : 0;
print "Peak execution estimate (main + worst-case interrupt):\n";
printf "  main = %d, worst interrupt = %d (%s), total = %d\n",
      $main_cost, $max_iv, $max_iv_name, $main_cost + $max_iv;
print "  Note: on Cortex-M, interrupts use the main stack (MSP), not the stack of the interrupted task.\n";
print "  Each FreeRTOS task stack only needs room for the exception frame (32 bytes without FPU).\n";

print "\n";

# Worst-case call paths
sub short_name {
    my $n = shift;
    return $n unless $n =~ /^(.*)@(.*)$/;
    my ($func, $file) = ($1, $2);
    $file =~ s/^.*\///;
    return $ambiguous{$func} ? "$func\@$file" : $func;
}

foreach my $func (@path_funcs) {
    my @starts = defined($nodes_of{$func}) ? @{$nodes_of{$func}} : ();
    print "Unknown function for --path: $func\n\n" unless @starts;
    foreach my $f (@starts) {
	printf "Worst-case path of %s (cost %d):\n", short_name($f), $total_cost{$f};
	my %seen;
	while (defined($f) && !$seen{$f}) {
	    $seen{$f} = 1;
	    printf "  %-40s %8d %8d\n", short_name($f), $total_cost{$f} || 0, $frame_size{$f} || 0;
	    my $next = $worst_callee{$f};
	    if (defined($next) && defined($call_graph{$f}->{$next}) && $call_graph{$f}->{$next} eq "t") {
		print "    (tail call)\n";
	    }
	    $f = $next;
	}
	print "\n";
    }
}

if (@calls_files) {
    printf "Call edges added via --calls: %d\n", $num_added_calls;
    printf "Functions treated as leaf: %s\n", join(" ", sort keys %leaf) if %leaf;
}
printf "Assumed cost of unresolved functions: %d bytes\n", $unresolved_cost;
print "The following functions were not resolved (number of calling functions):\n";
foreach (sort keys %unresolved) { printf "  %-30s %d\n", $_, $unresolved{$_}; }
