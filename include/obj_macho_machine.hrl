%%% File    : macho_machine.hrl
%%% Author  : Tony Rogvall <tony@rogvall.se>
%%% Description : mach-o format machine types
%%% Created : 14 Sep 2009 by Tony Rogvall <tony@rogvall.se>

-ifndef(__MACHO_MACHINE_HRL__).
-define(__MACHO_MACHINE_HRL__, true).

-include("stdbits.hrl").

%%
%% Capability bits used in the definition of cpu_type.
%% 
-define(CPU_ARCH_MASK,	16#ff000000).		%% mask for architecture bits 
-define(CPU_ARCH_ABI64,	16#01000000).		%% 64 bit ABI 

%%
%%	Machine types known by all.
 
 
-define(CPU_TYPE_ANY,		( -1)).

-define(CPU_TYPE_VAX,		(1)).
%% skip				(2)	
%% skip				(3)	
%% skip				(4)	
%% skip				(5)	
-define(CPU_TYPE_MC680x0,	(6)).
-define(CPU_TYPE_X86,		(7)).
-define(CPU_TYPE_I386,		?CPU_TYPE_X86).		%% compatibility 
-define(CPU_TYPE_X86_64,	(?CPU_TYPE_X86 bor ?CPU_ARCH_ABI64)).

%% skip CPU_TYPE_MIPS		(8)	
%% skip 			(9)	
-define(CPU_TYPE_MC98000,	(10)).
-define(CPU_TYPE_HPPA,          (11)).
-define(CPU_TYPE_ARM,	        (12)).
-define(CPU_TYPE_ARM64,	        (?CPU_TYPE_ARM bor ?CPU_ARCH_ABI64)).
-define(CPU_TYPE_MC88000,	(13)).
-define(CPU_TYPE_SPARC,		(14)).
-define(CPU_TYPE_I860,		(15)).
%% skip	CPU_TYPE_ALPHA		(16)
%% skip				(17)	
-define(CPU_TYPE_POWERPC,	(18)).
-define(CPU_TYPE_POWERPC64,	(?CPU_TYPE_POWERPC bor ?CPU_ARCH_ABI64)).

%%
%%	Machine subtypes (these are defined here, instead of in a machine
%%	dependent directory, so that any program can get all definitions
%%	regardless of where is it compiled).
 

%%
%% Capability bits used in the definition of cpu_subtype.
 
-define(CPU_SUBTYPE_MASK,	16#ff000000).	%% mask for feature flags 
-define(CPU_SUBTYPE_LIB64,	16#80000000).	%% 64 bit libraries 

%%
%%	Object files that are hand-crafted to run on any
%%	implementation of an architecture are tagged with
%%	CPU_SUBTYPE_MULTIPLE.  This functions essentially the same as
%%	the "ALL" subtype of an architecture except that it allows us
%%	to easily find object files that may need to be modified
%%	whenever a new implementation of an architecture comes out.
%%
%%	It is the responsibility of the implementor to make sure the
%%	software handles unsupported implementations elegantly.
 
-define(CPU_SUBTYPE_MULTIPLE,		(-1)).
-define(CPU_SUBTYPE_LITTLE_ENDIAN,	(0)).
-define(CPU_SUBTYPE_BIG_ENDIAN,		(1)).

%%
%%     Machine threadtypes.
%%     This is none - not defined - for most machine types/subtypes.
 
%% -define(CPU_THREADTYPE_NONE,	((cpu_threadtype_t) 0)).

%%
%%	VAX subtypes (these do%%not* necessary conform to the actual cpu
%%	ID assigned by DEC available via the SID register).
 

-define(CPU_SUBTYPE_VAX_ALL,	(0)).
-define(CPU_SUBTYPE_VAX780,	(1)).
-define(CPU_SUBTYPE_VAX785,	(2)).
-define(CPU_SUBTYPE_VAX750,	(3)).
-define(CPU_SUBTYPE_VAX730,	(4)).
-define(CPU_SUBTYPE_UVAXI,	(5)).
-define(CPU_SUBTYPE_UVAXII,	(6)).
-define(CPU_SUBTYPE_VAX8200,	(7)).
-define(CPU_SUBTYPE_VAX8500,	(8)).
-define(CPU_SUBTYPE_VAX8600,	(9)).
-define(CPU_SUBTYPE_VAX8650,	(10)).
-define(CPU_SUBTYPE_VAX8800,	(11)).
-define(CPU_SUBTYPE_UVAXIII,	(12)).

%%
%% 	6816#0 subtypes
%%
%% The subtype definitions here are unusual for historical reasons.
%% NeXT used to consider 68030 code as generic 68000 code.  For
%% backwards compatability:
%% 
%%	CPU_SUBTYPE_MC68030 symbol has been preserved for source code
%%	compatability.
%%
%%	CPU_SUBTYPE_MC6816#0_ALL has been defined to be the same
%%	subtype as CPU_SUBTYPE_MC68030 for binary comatability.
%%
%%	CPU_SUBTYPE_MC68030_ONLY has been added to allow new object
%%	files to be tagged as containing 68030-specific instructions.
 

-define(CPU_SUBTYPE_MC680x0_ALL,	(1)).
-define(CPU_SUBTYPE_MC68030,		(1)). %% compat 
-define(CPU_SUBTYPE_MC68040,		(2)).
-define(CPU_SUBTYPE_MC68030_ONLY,	(3)).

%%
%%	I386 subtypes
 

-define(CPU_SUBTYPE_INTEL(F,M),	( (F) + ((M) bsl 4))).

-define(CPU_SUBTYPE_I386_ALL,	?CPU_SUBTYPE_INTEL(3, 0)).
-define(CPU_SUBTYPE_386,	?CPU_SUBTYPE_INTEL(3, 0)).
-define(CPU_SUBTYPE_486,	?CPU_SUBTYPE_INTEL(4, 0)).
-define(CPU_SUBTYPE_486SX,	?CPU_SUBTYPE_INTEL(4, 8)). %% 8 << 4 = 128
-define(CPU_SUBTYPE_586,	?CPU_SUBTYPE_INTEL(5, 0)).
-define(CPU_SUBTYPE_PENT,	?CPU_SUBTYPE_INTEL(5, 0)).
-define(CPU_SUBTYPE_PENTPRO,	?CPU_SUBTYPE_INTEL(6, 1)).
-define(CPU_SUBTYPE_PENTII_M3,	?CPU_SUBTYPE_INTEL(6, 3)).
-define(CPU_SUBTYPE_PENTII_M5,	?CPU_SUBTYPE_INTEL(6, 5)).
-define(CPU_SUBTYPE_CELERON,		?CPU_SUBTYPE_INTEL(7, 6)).
-define(CPU_SUBTYPE_CELERON_MOBILE,	?CPU_SUBTYPE_INTEL(7, 7)).
-define(CPU_SUBTYPE_PENTIUM_3,		?CPU_SUBTYPE_INTEL(8, 0)).
-define(CPU_SUBTYPE_PENTIUM_3_M,	?CPU_SUBTYPE_INTEL(8, 1)).
-define(CPU_SUBTYPE_PENTIUM_3_XEON,	?CPU_SUBTYPE_INTEL(8, 2)).
-define(CPU_SUBTYPE_PENTIUM_M,		?CPU_SUBTYPE_INTEL(9, 0)).
-define(CPU_SUBTYPE_PENTIUM_4,		?CPU_SUBTYPE_INTEL(10, 0)).
-define(CPU_SUBTYPE_PENTIUM_4_M,	?CPU_SUBTYPE_INTEL(10, 1)).
-define(CPU_SUBTYPE_ITANIUM,		?CPU_SUBTYPE_INTEL(11, 0)).
-define(CPU_SUBTYPE_ITANIUM_2,		?CPU_SUBTYPE_INTEL(11, 1)).
-define(CPU_SUBTYPE_XEON,		?CPU_SUBTYPE_INTEL(12, 0)).
-define(CPU_SUBTYPE_XEON_MP,		?CPU_SUBTYPE_INTEL(12, 1)).

-define(CPU_SUBTYPE_INTEL_FAMILY(X),	((X) band 15)).
-define(CPU_SUBTYPE_INTEL_FAMILY_MAX,	15).

-define(CPU_SUBTYPE_INTEL_MODEL(X),	((X) bsr 4)).
-define(CPU_SUBTYPE_INTEL_MODEL_ALL,    0).

%%
%%	X86 subtypes.
 

-define(CPU_SUBTYPE_X86_ALL,		(3)).
-define(CPU_SUBTYPE_X86_64_ALL,		(3)).
-define(CPU_SUBTYPE_X86_ARCH1,		(4)).


%% -define(CPU_THREADTYPE_INTEL_HTT	((cpu_threadtype_t) 1)

%%
%%	Mips subtypes.
 

-define(CPU_SUBTYPE_MIPS_ALL,	(0)).
-define(CPU_SUBTYPE_MIPS_R2300,	(1)).
-define(CPU_SUBTYPE_MIPS_R2600,	(2)).
-define(CPU_SUBTYPE_MIPS_R2800,	(3)).
-define(CPU_SUBTYPE_MIPS_R2000a,(4)).	%% pmax 
-define(CPU_SUBTYPE_MIPS_R2000,	(5)).
-define(CPU_SUBTYPE_MIPS_R3000a,(6)).	%% 3max 
-define(CPU_SUBTYPE_MIPS_R3000,	(7)).

%%
%%	MC98000 (PowerPC) subtypes
 
-define(CPU_SUBTYPE_MC98000_ALL, (0)).
-define(CPU_SUBTYPE_MC98601,	(1)).

%%
%%	HPPA subtypes for Hewlett-Packard HP-PA family of
%%	risc processors. Port by NeXT to 700 series. 
 

-define(CPU_SUBTYPE_HPPA_ALL,		(0)).
-define(CPU_SUBTYPE_HPPA_7100,		(0)). %% compat 
-define(CPU_SUBTYPE_HPPA_7100LC,	(1)).

%%
%%	MC88000 subtypes.
 
-define(CPU_SUBTYPE_MC88000_ALL,	(0)).
-define(CPU_SUBTYPE_MC88100,	(1)).
-define(CPU_SUBTYPE_MC88110,	(2)).

%%
%%	SPARC subtypes
 
-define(CPU_SUBTYPE_SPARC_ALL,		(0)).

%%
%%	I860 subtypes
 
-define(CPU_SUBTYPE_I860_ALL,	(0)).
-define(CPU_SUBTYPE_I860_860,	(1)).

%%
%%	PowerPC subtypes
 
-define(CPU_SUBTYPE_POWERPC_ALL,	(0)).
-define(CPU_SUBTYPE_POWERPC_601,	(1)).
-define(CPU_SUBTYPE_POWERPC_602,	(2)).
-define(CPU_SUBTYPE_POWERPC_603,	(3)).
-define(CPU_SUBTYPE_POWERPC_603e,	(4)).
-define(CPU_SUBTYPE_POWERPC_603ev,	(5)).
-define(CPU_SUBTYPE_POWERPC_604,	(6)).
-define(CPU_SUBTYPE_POWERPC_604e,	(7)).
-define(CPU_SUBTYPE_POWERPC_620,	(8)).
-define(CPU_SUBTYPE_POWERPC_750,	(9)).
-define(CPU_SUBTYPE_POWERPC_7400,	(10)).
-define(CPU_SUBTYPE_POWERPC_7450,	(11)).
-define(CPU_SUBTYPE_POWERPC_970,	(100)).

%%
%%	ARM subtypes
 
-define(CPU_SUBTYPE_ARM_ALL,             (0)).
-define(CPU_SUBTYPE_ARM_V4T,             (5)).
-define(CPU_SUBTYPE_ARM_V6,              (6)).
-define(CPU_SUBTYPE_ARM_V5TEJ,           (7)).
-define(CPU_SUBTYPE_ARM_XSCALE,		(8)).
-define(CPU_SUBTYPE_ARM_V7,		(9)).
-define(CPU_SUBTYPE_ARM_V7F,		(10)). %% Cortex A9
-define(CPU_SUBTYPE_ARM_V7K,	        (12)). %% Kirkwood40 

%%
%%	CPU families (sysctl hw.cpufamily)
%%
%% These are meant to identify the CPU's marketing name - an
%% application can map these to (possibly) localized strings.
%% NB: the encodings of the CPU families are intentionally arbitrary.
%% There is no ordering, and you should never try to deduce whether
%% or not some feature is available based on the family.
%% Use feature flags (eg, hw.optional.altivec) to test for optional
%% functionality.
 
-define(CPUFAMILY_UNKNOWN,   		0).
-define(CPUFAMILY_POWERPC_G3,		16#cee41549).
-define(CPUFAMILY_POWERPC_G4,		16#77c184ae).
-define(CPUFAMILY_POWERPC_G5,		16#ed76d8aa).
-define(CPUFAMILY_INTEL_6_13,		16#aa33392b).
-define(CPUFAMILY_INTEL_YONAH,		16#73d67300).
-define(CPUFAMILY_INTEL_MEROM,		16#426f69ef).
-define(CPUFAMILY_INTEL_PENRYN,		16#78ea4fbc).
-define(CPUFAMILY_INTEL_NEHALEM,	16#6b5a4cd2).
-define(CPUFAMILY_INTEL_WESTMERE,	16#573b5eec).
-define(CPUFAMILY_INTEL_SANDYBRIDGE,	16#5490b78c).
-define(CPUFAMILY_INTEL_IVYBRIDGE,	16#1f65e835).
-define(CPUFAMILY_ARM_9,		16#e73283ae).
-define(CPUFAMILY_ARM_11,		16#8ff620d8).
-define(CPUFAMILY_ARM_XSCALE,		16#53b005f5).
-define(CPUFAMILY_ARM_13,		16#0cc90e64).
-define(CPUFAMILY_ARM_14,		16#96077ef1).

-endif.

