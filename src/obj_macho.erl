%%% File    : obj_macho.erl
%%% Author  : Tony Rogvall <tony@rogvall.se>
%%% Description : Mach-o file format reader
%%% Created : 14 Sep 2009 by Tony Rogvall <tony@rogvall.se>

-module(obj_macho).

-include("../include/obj_macho.hrl").

-export([load/1, load/2, load_handle/2]).
-export([symbols/1]).
-export([load_segments/1]).
-export([lookup_symbol_value/2]).
-export([ident/1]).

dec_ident(Handle) ->
    case obj_gfile:read(Handle,0,4) of
	{ok,<<?uint32(?MH_MAGIC,big)>>} ->    {ok,[32,big]};
	{ok,<<?uint32(?MH_CIGAM,big)>>} ->    {ok,[32,little]};
	{ok,<<?uint32(?MH_MAGIC_64,big)>>} -> {ok,[64,big]};
	{ok,<<?uint32(?MH_CIGAM_64,big)>>} -> {ok,[64,little]};
	{ok,<<?uint32(?FAT_MAGIC,big)>>} ->   {ok,[fat,big]};
	{ok,<<?uint32(?FAT_CIGAM,big)>>} ->   {ok,[fat,little]};
	_ -> {error,bad_magic}
    end.

cputype() ->
    #{ ?CPU_TYPE_ANY => any,
       ?CPU_TYPE_VAX => vax,
       ?CPU_TYPE_MC680x0 => mc680x0,
       ?CPU_TYPE_I386   => i386,
       ?CPU_TYPE_X86_64 => x86_64,
       ?CPU_TYPE_MC98000 => mc98000,
       ?CPU_TYPE_HPPA => hppa,
       ?CPU_TYPE_ARM => arm,
       ?CPU_TYPE_ARM64 => arm64,
       ?CPU_TYPE_MC88000 => mc88000,
       ?CPU_TYPE_SPARC => sparc,
       ?CPU_TYPE_I860 => i860,
       ?CPU_TYPE_POWERPC => powerpc,
       ?CPU_TYPE_POWERPC64 => powerpc64 }.

cpusubtype(i386) ->
    #{ ?CPU_SUBTYPE_MULTIPLE => multiple,
       ?CPU_SUBTYPE_LITTLE_ENDIAN => little,
       ?CPU_SUBTYPE_BIG_ENDIAN => big,
       ?CPU_SUBTYPE_386 => i386,
       ?CPU_SUBTYPE_486 => i486,
       ?CPU_SUBTYPE_486SX => i486sx,
       ?CPU_SUBTYPE_586 => i586,
       ?CPU_SUBTYPE_PENTPRO => pentpro,
       ?CPU_SUBTYPE_PENTII_M3 => pentii_m3,
       ?CPU_SUBTYPE_PENTII_M5 => pentii_m5,
       ?CPU_SUBTYPE_CELERON => celeron,
       ?CPU_SUBTYPE_CELERON_MOBILE => celeron_mobile,
       ?CPU_SUBTYPE_PENTIUM_3 => pentium_3,
       ?CPU_SUBTYPE_PENTIUM_3_M => pentium_3_m,
       ?CPU_SUBTYPE_PENTIUM_3_XEON => pentium_3_xeon,
       ?CPU_SUBTYPE_PENTIUM_M => pentium_m,
       ?CPU_SUBTYPE_PENTIUM_4 => pentium_4,
       ?CPU_SUBTYPE_PENTIUM_4_M => pentium_4_m,
       ?CPU_SUBTYPE_ITANIUM => itanium,
       ?CPU_SUBTYPE_ITANIUM_2 => itanium_2,
       ?CPU_SUBTYPE_XEON => xeon,
       ?CPU_SUBTYPE_XEON_MP => xeon_mp };
cpusubtype(x86_64) ->
    #{ ?CPU_SUBTYPE_X86_ALL    => all,
       %% ?CPU_SUBTYPE_X86_64_ALL => all,
       ?CPU_SUBTYPE_X86_ARCH1 => arch1 };
cpusubtype(arm) ->
    #{ ?CPU_SUBTYPE_ARM_ALL => all,
	     ?CPU_SUBTYPE_ARM_V4T => v4t,
	     ?CPU_SUBTYPE_ARM_V6  => v6,
	     ?CPU_SUBTYPE_ARM_V5TEJ => v5tej,
	     ?CPU_SUBTYPE_ARM_XSCALE => xscale,
	     ?CPU_SUBTYPE_ARM_V7 => v7,
	     ?CPU_SUBTYPE_ARM_V7F => v7f,  %% cortext A9
	     ?CPU_SUBTYPE_ARM_V7K => v8k   %% Kirkwood40 
	   };
cpusubtype(_) ->
    #{}.

%% the high byte has flags: LIB64 in programs for x86_64
dec_cpusubtype(CPU, Subtype) ->
    maps:get(Subtype band 16#ffffff, cpusubtype(CPU), Subtype).


filetype() ->
    #{
      ?MH_OBJECT => object,		%% relocatable object file 
      ?MH_EXECUTE => execute,		%% demand paged executable file 
      ?MH_FVMLIB  => fvmlib,		%% fixed VM shared library file 
      ?MH_CORE    => code,		%% core file 
      ?MH_PRELOAD => preload,		%% preloaded executable file 
      ?MH_DYLIB   => dylib,		%% dynamically bound shared library 
      ?MH_DYLINKER => dylinker,		%% dynamic link editor 
      ?MH_BUNDLE   => bundle,		%% dynamically bound bundle file 
      ?MH_DYLIB_STUB => dylib_stub,	%% shared library stub for static 
                                        %%  linking only, no section contents 
      ?MH_DSYM       => dsym,		%% companion file with only debug 
					%%  sections 
      ?MH_KEXT_BUNDLE => kext_bundle     %% x86_64 kexts 
     }.

%% decode ONE flag
-spec decode_flag(Flags::integer(), Mask::integer(), Name::atom()) ->
			 [] | [Name::atom()].

decode_flag(Flags, Mask, Name) ->
    if Flags band Mask =:= Mask ->
	    [Name]; 
       true -> []
    end.

decode_flags(Flags) ->
    lists:append(
      [decode_flag(Flags,?MH_NOUNDEFS,noundefs),
       decode_flag(Flags,?MH_INCRLINK,incrlink),
       decode_flag(Flags,?MH_DYLDLINK,dyldlink),
       decode_flag(Flags,?MH_BINDATLOAD,bindatload),
       decode_flag(Flags,?MH_PREBOUND,prebound),
       decode_flag(Flags,?MH_SPLIT_SEGS,split_segs),
       decode_flag(Flags,?MH_LAZY_INIT,lazy_init),
       decode_flag(Flags,?MH_TWOLEVEL,twolevel),
       decode_flag(Flags,?MH_FORCE_FLAT,force_flat),
       decode_flag(Flags,?MH_NOMULTIDEFS,nomultidefs),
       decode_flag(Flags,?MH_NOFIXPREBINDING,nofixprebinding),
       decode_flag(Flags,?MH_PREBINDABLE ,prebindable ),
       decode_flag(Flags,?MH_ALLMODSBOUND,allmodsbound),
       decode_flag(Flags,?MH_SUBSECTIONS_VIA_SYMBOLS,subsections_via_symbols),
       decode_flag(Flags,?MH_CANONICAL,canonical),
       decode_flag(Flags,?MH_WEAK_DEFINES,weak_defines),
       decode_flag(Flags,?MH_BINDS_TO_WEAK,binds_to_weak),
       decode_flag(Flags,?MH_ALLOW_STACK_EXECUTION,allow_stack_execution),
       decode_flag(Flags,?MH_ROOT_SAFE,root_safe),
       decode_flag(Flags,?MH_SETUID_SAFE,setuid_safe),
       decode_flag(Flags,?MH_NO_REEXPORTED_DYLIBS,no_reexported_dylibs),
       decode_flag(Flags,?MH_PIE,pie)
      ]).
	      
load_header(Ident,Offset,Handle) ->
    Size = case Ident of
	       [32,_] -> 28;
	       [64,_] -> 32
	   end,
    {ok,Bin} = obj_gfile:read(Handle, Offset, Size),
    case Ident of
	[32,little|_] ->
	    <<?MACH_HEADER(Magic,Cputype,Cpusubtype,Filetype,
			   Ncmds,Sizeofcmds,Flags,little)>> = Bin;
	[32,big|_] ->
	    <<?MACH_HEADER(Magic,Cputype,Cpusubtype,Filetype,
			   Ncmds,Sizeofcmds,Flags,big)>> = Bin;
	[64,little|_] ->
	    <<?MACH_HEADER64(Magic,Cputype,Cpusubtype,Filetype,
			   Ncmds,Sizeofcmds,Flags,_Res,little)>> = Bin;
	[64,big|_] ->
	    <<?MACH_HEADER64(Magic,Cputype,Cpusubtype,Filetype,
			     Ncmds,Sizeofcmds,Flags,_Res,big)>> = Bin
    end,
    CPU = maps:get(Cputype,cputype(),Cputype),
    SUB = dec_cpusubtype(CPU,Cpusubtype),
    TYPE = maps:get(Filetype,filetype(),Filetype),
    #mach_header { ident = Ident,
		   magic = Magic,
		   cputype = CPU,
		   cpusubtype = SUB,
		   filetype = TYPE,
		   ncmds = Ncmds,
		   sizeofcmds = Sizeofcmds,
		   flags = decode_flags(Flags),
		   offset = Offset
		 }.

load_fat_archs([_,Endian], Handle) ->
    {ok,Bin} = obj_gfile:read(Handle, 0, 8),
    case Bin of
	<<?uint32(?FAT_MAGIC,big), ?uint32(NFatArch,big)>> ->
	    {ok,Bin1} = obj_gfile:read(Handle,8,NFatArch*20),
	    dec_fat_archs_(NFatArch, Endian, Bin1, []);
	<<?uint32(?FAT_CIGAM,big), ?uint32(NFatArch,big)>> ->
	    {ok,Bin1} = obj_gfile:read(Handle,8,NFatArch*20),
	    dec_fat_archs_(NFatArch, Endian, Bin1, [])
    end.

dec_fat_archs_(0, _, _Bin, Acc) ->
    lists:reverse(Acc);
dec_fat_archs_(I, little, Bin, Acc) ->
    <<?FAT_ARCH(Cputype,Cpusubtype,Offset,Size,Align,little),
      Bin1/binary>> = Bin,
    CPU = maps:get(Cputype,cputype(),Cputype),
    F = #fat_arch { cputype = CPU,
		    cpusubtype = dec_cpusubtype(CPU,Cpusubtype),
		    offset = Offset,
		    size = Size,
		    align = Align },
    dec_fat_archs_(I-1, little, Bin1, [F|Acc]);
dec_fat_archs_(I, big, Bin, Acc) ->
    <<?FAT_ARCH(Cputype,Cpusubtype,Offset,Size,Align,big),
      Bin1/binary>> = Bin,
    CPU = maps:get(Cputype,cputype(),Cputype),
    F = #fat_arch { cputype = CPU,
		    cpusubtype = dec_cpusubtype(CPU,Cpusubtype),
		    offset = Offset,
		    size = Size,
		    align = Align },
    dec_fat_archs_(I-1, big, Bin1, [F|Acc]).

load_fat_headers(_Handle,[],Acc) ->
    lists:reverse(Acc);
load_fat_headers(Handle,[#fat_arch { offset=Offset}|Fs],Acc) ->
    Handle1 = obj_gfile:offset(Handle,Offset),
    {ok,Ident} = dec_ident(Handle1),
    Hdr = load_header(Ident,Offset,Handle),
    load_fat_headers(Handle,Fs,[Hdr|Acc]).

load_headers(Handle) ->
    case dec_ident(Handle) of
	{ok,[fat,Endian]} ->
	    Archs = load_fat_archs([fat,Endian],Handle),
	    {ok, load_fat_headers(Handle,Archs,[])};
	{ok,Ident} ->
	    Hdr = load_header(Ident,0,Handle),
	    {ok,[Hdr]};
	Error ->
	    Error
    end.


command() ->
    #{ ?LC_SEGMENT => segment,
       ?LC_SYMTAB => symtab,
       ?LC_SYMSEG => symseg,
       ?LC_THREAD => thread,
       ?LC_UNIXTHREAD => unixthread,
       ?LC_LOADFVMLIB => loadfvmlib,
       ?LC_IDFVMLIB => idfvmlib,
       ?LC_IDENT => ident,
       ?LC_FVMFILE => fvmfile,
       ?LC_PREPAGE => prepage,
       ?LC_DYSYMTAB => dysymtab,
       ?LC_LOAD_DYLIB => load_dylib,
       ?LC_ID_DYLIB => id_dylib,
       ?LC_LOAD_DYLINKER => load_dylinker,
       ?LC_ID_DYLINKER => id_dylinker,
       ?LC_PREBOUND_DYLIB => prebound_dylib,
       ?LC_ROUTINES => routines,
       ?LC_SUB_FRAMEWORK => sub_framework,
       ?LC_SUB_UMBRELLA => sub_umbrella,
       ?LC_SUB_CLIENT => sub_client,
       ?LC_SUB_LIBRARY  => sub_library,
       ?LC_TWOLEVEL_HINTS => twolevel_hints,
       ?LC_PREBIND_CKSUM  => prebind_cksum,
       ?LC_LOAD_WEAK_DYLIB  => load_weak_dylib,
       ?LC_SEGMENT_64 => segment_64,
       ?LC_ROUTINES_64 => routines_64,
       ?LC_UUID	=> uuid,
       ?LC_RPATH  => rpath,
       ?LC_CODE_SIGNATURE => code_signature,
       ?LC_SEGMENT_SPLIT_INFO => segment_split_info,
       ?LC_REEXPORT_DYLIB  => reexport_dylib,
       ?LC_LAZY_LOAD_DYLIB => lazy_load_dylib,
       ?LC_ENCRYPTION_INFO => encryption_info,
       ?LC_DYLD_INFO => dyld_info ,
       ?LC_DYLD_INFO_ONLY => dyld_info_only,
       ?LC_LOAD_UPWARD_DYLIB => load_upward_dylib,
       ?LC_VERSION_MIN_MACOSX => version_min_macosx,
       ?LC_VERSION_MIN_IPHONEOS => version_min_iphoneos,
       ?LC_FUNCTION_STARTS => function_starts,
       ?LC_DYLD_ENVIRONMENT => dyld_environment,
       ?LC_MAIN => main,
       ?LC_DATA_IN_CODE => data_in_code,
       ?LC_SOURCE_VERSION => source_version,
       ?LC_DYLIB_CODE_SIGN_DRS => dylib_code_sign_drs
     }.

load_commands(Handle, Hdr) ->
    [WordSz,Endian|_] = Hdr#mach_header.ident,
    HdrSize = if WordSz =:= 32 -> 7*4; WordSz =:= 64 -> 8*4 end,
    {ok,Bin} = obj_gfile:read(Handle,HdrSize,Hdr#mach_header.sizeofcmds),
    load_commands(Handle, Hdr#mach_header.ncmds, WordSz, Endian, Bin, []).

load_commands(_Handle, 0, _W, _E, _Bin, Acc) ->
    {ok,lists:reverse(Acc)};
load_commands(Handle,I, W, big, 
	      <<?uint32(Cmd,big),
		?uint32(CmdSize,big),Bin1/binary>>, Acc) ->
    Size = (CmdSize - 8),
    <<CmdData:Size/binary, Bin2/binary>> = Bin1,
    C = maps:get(Cmd,command(),Cmd),
    Command = decode_command(Handle,C,W,big,CmdData),
    load_commands(Handle,I-1, W, big, Bin2, [Command | Acc]);
load_commands(Handle,I,W,little, 
	      <<?uint32(Cmd,little),
		?uint32(CmdSize,little),Bin1/binary>>,Acc) ->
    Size = (CmdSize - 8),
    <<CmdData:Size/binary, Bin2/binary>> = Bin1,
    C = maps:get(Cmd,command(),Cmd),
    Command = decode_command(Handle,C,W,little,CmdData),
    load_commands(Handle,I-1,W,little,Bin2,[Command | Acc]).


decode_command(_Handle,segment,_W,Endian,Data) ->
    Gf = obj_gfile:binary(Data),
    S0 = obj_gfile:read_record(Gf, ?SEGMENT_COMMAND_RECORD(segment,
						       byte_size(Data)+8),
			   0, Endian),
    Sections = decode_sections(S0#segment_command.nsects, 
			       Gf, ?SEGMENT_COMMAND_RECORD_SIZE,
			       Endian, []),
    S0#segment_command { 
      maxprot = decode_vm_prot(S0#segment_command.maxprot),
      initprot = decode_vm_prot(S0#segment_command.initprot),
      flags = decode_sg_flags(S0#segment_command.flags),
      sections = Sections
     };
decode_command(_Handle,segment_64,_W,Endian,Data) ->
    Gf = obj_gfile:binary(Data),
    S0 = obj_gfile:read_record(Gf, ?SEGMENT_COMMAND_64_RECORD(segment_64,
							  byte_size(Data)+8),
			   0, Endian),
    Sections = decode_sections_64(S0#segment_command_64.nsects, 
				  Gf, ?SEGMENT_COMMAND_64_RECORD_SIZE,
				  Endian, []),
    S0#segment_command_64 { 
      maxprot = decode_vm_prot(S0#segment_command_64.maxprot),
      initprot = decode_vm_prot(S0#segment_command_64.initprot),
      flags = decode_sg_flags(S0#segment_command_64.flags),
      sections = Sections
     };

decode_command(Handle,symtab,W,little,Data) ->
    << ?SYMTAB_COMMAND(SymOff,NSyms,StrOff,StrSize,little) >> = Data,
    Symbols0 = if W =:= 32 ->
		       decode_nlist(Handle, NSyms, SymOff, little, []);
		  W =:= 64 ->
		       decode_nlist_64(Handle, NSyms, SymOff, little, [])
	       end,
    {ok,Strings} = obj_gfile:read(Handle, StrOff, StrSize),
    Symbols = set_symbol_names(Symbols0, Strings),
    #symtab_command { cmd = symtab, cmdsize = byte_size(Data)+8,
		      symoff = SymOff,
		      nsyms = NSyms,
		      stroff = StrOff,
		      strsize = StrSize,
		      symbols = Symbols
		    };
decode_command(Handle,symtab,W,big,Data) ->
    << ?SYMTAB_COMMAND(SymOff,NSyms,StrOff,StrSize,big) >> = Data,
    Symbols0 = if W =:= 32 ->
		       decode_nlist(Handle, NSyms, SymOff, big, []);
		  W =:= 64 ->
		       decode_nlist_64(Handle, NSyms, SymOff, big, [])
	      end,
    {ok,Strings} = obj_gfile:read(Handle, StrOff, StrSize),
    Symbols = set_symbol_names(Symbols0, Strings),
    #symtab_command { cmd = symtab, cmdsize = byte_size(Data)+8,
		      symoff = SymOff,
		      nsyms = NSyms,
		      stroff = StrOff,
		      strsize = StrSize,
		      symbols = Symbols
		    };
decode_command(_Handle,Command,_WordSize,_Endian,Data) ->
    {Command, Data}.

decode_nlist(_Handle, 0, _Offset, _E, Acc) ->
    lists:reverse(Acc);
decode_nlist(Handle, I, Offset, Endian, Acc) ->
    N0 = obj_gfile:read_record(Handle, ?NLIST_RECORD, Offset, Endian),
    N = N0#nlist { n_type = decode_nlist_type(N0#nlist.n_type) },
    decode_nlist(Handle, I-1, Offset+12, Endian, [N|Acc]).

decode_nlist_64(_Handle, 0, _Offset, _E, Acc) ->
    lists:reverse(Acc);
decode_nlist_64(Handle, I, Offset, Endian, Acc) ->
    N0 = obj_gfile:read_record(Handle, ?NLIST_64_RECORD, Offset, Endian),
    N = N0#nlist_64 { n_type = decode_nlist_type(N0#nlist_64.n_type) },
    decode_nlist_64(Handle, I-1, Offset+16, Endian, [N|Acc]).

decode_nlist_type(Type) ->
    T =
	if Type band ?N_STAB =/= 0 ->
		maps:get(Type band 16#fe,n_stab());
	   true ->
		maps:get(Type band ?N_TYPE, n_type())
	end,
    if Type band ?N_EXT =:= 0 -> [T];
       true -> [ext,T]
    end.
	   
n_type() ->
    #{
      ?N_UNDF => undef,
      ?N_ABS  => abs,
      ?N_SECT => sect,
      ?N_PBUD => pbud,
      ?N_INDR => indr
      }.

n_stab() ->
    #{
      ?N_GSYM => gsym,
      ?N_FNAME => fname,
      ?N_FUN => 'fun',
      ?N_STSYM => stsym,
      ?N_LCSYM => lcsym,
      ?N_BNSYM => bnsym,
      ?N_OPT => opt,
      ?N_RSYM => rsym,
      ?N_SLINE => sline,
      ?N_ENSYM => ensym,
      ?N_SSYM => ssym,
      ?N_SO => so,
      ?N_OSO => oso,
      ?N_LSYM => lsym,
      ?N_BINCL => bincl,
      ?N_SOL => sol,
      ?N_PARAMS  => params ,
      ?N_VERSION => version,
      ?N_OLEVEL  => olevel ,
      ?N_PSYM => psym,
      ?N_EINCL => eincl,
      ?N_ENTRY => entry,
      ?N_LBRAC => lbrac,
      ?N_EXCL => excl,
      ?N_RBRAC => rbrac,
      ?N_BCOMM => bcomm,
      ?N_ECOMM => ecomm,
      ?N_ECOML => ecoml,
      ?N_LENG => leng,
      ?N_PC => pc 
     }.


set_symbol_names([N=#nlist{n_strx=Offset}|Ns], Strings) ->
    [N#nlist { n_name=get_cstring(Strings,Offset) } |
     set_symbol_names(Ns, Strings)];
set_symbol_names([N=#nlist_64{n_strx=Offset}|Ns], Strings) ->
    [N#nlist_64 { n_name=get_cstring(Strings,Offset) } |
     set_symbol_names(Ns, Strings)];
set_symbol_names([], _Strings) ->
    [].

get_cstring(_, 0) -> "";
get_cstring(StringTab, Offset) -> 
    <<_:Offset/binary, String1/binary>> = StringTab,
    get_cstring_(String1, []).

get_cstring_(<<0,_/binary>>, Acc) ->
    lists:reverse(Acc);
get_cstring_(<<>>, Acc) ->
    lists:reverse(Acc);
get_cstring_(<<C,Cs/binary>>, Acc) ->
    get_cstring_(Cs, [C|Acc]).

lookup_symbol_value(M, Name) ->
    case lists:keyfind(symtab, #symtab_command.cmd, M#macho.commands) of
	false -> undefined;
	SymTab ->
	    case find_symbol_by_name(Name, SymTab#symtab_command.symbols) of
		[] -> undefined;
		[#nlist{n_value=Value}] -> Value;
		[#nlist_64{n_value=Value}] -> Value
	    end
    end.

%% api may return serveral matches in the future
find_symbol_by_name(Name, [N=#nlist { n_name=Name }|_]) ->
    [N];
find_symbol_by_name(Name, [N=#nlist_64 { n_name=Name }|_]) ->
    [N];
find_symbol_by_name(Name, [_|Ns]) ->
    find_symbol_by_name(Name,Ns);
find_symbol_by_name(_Name, []) ->
    [].

	     
decode_sections(0,_Gf,_Offset,_E,Acc) ->
    lists:reverse(Acc);
decode_sections(I, Gf, Offset,Endian,Acc) ->
    S0 = obj_gfile:read_record(Gf,?SECTION_RECORD,Offset,Endian),
    S = S0#section { flags = decode_s_flags(S0#section.flags) },
    decode_sections(I-1, Gf, Offset+?SECTION_RECORD_SIZE, Endian, [S|Acc]).

decode_sections_64(0, _Gf, _Offset, _E, Acc) ->
    lists:reverse(Acc);
decode_sections_64(I, Gf, Offset, Endian,  Acc) ->
    S0 = obj_gfile:read_record(Gf,?SECTION_64_RECORD,Offset,Endian),
    S = S0#section_64 { flags = decode_s_flags(S0#section_64.flags) },
    decode_sections_64(I-1, Gf, Offset+?SECTION_64_RECORD_SIZE,Endian,[S|Acc]).


section_type() ->
    #{ ?S_REGULAR => regular,
       ?S_ZEROFILL => zerofill,
       ?S_CSTRING_LITERALS => cstring_literals,
       ?S_4BYTE_LITERALS => s_4byte_literals,
       ?S_8BYTE_LITERALS => s_8byte_literals,
       ?S_LITERAL_POINTERS => literal_pointers,
       ?S_NON_LAZY_SYMBOL_POINTERS => non_lazy_symbol_pointers,
       ?S_LAZY_SYMBOL_POINTERS	 => lazy_symbol_pointers,
       ?S_SYMBOL_STUBS		 => symbol_stubs,
       ?S_MOD_INIT_FUNC_POINTERS => mod_init_func_pointers,
       ?S_MOD_TERM_FUNC_POINTERS => mod_term_func_pointers,
       ?S_COALESCED		 => coalesced,
       ?S_GB_ZEROFILL		 => gb_zerofill,
       ?S_INTERPOSING		 => interposing,
       ?S_16BYTE_LITERALS	 => s_16byte_literals,
       ?S_DTRACE_DOF		 => dtrace_dof,
       ?S_LAZY_DYLIB_SYMBOL_POINTERS => lazy_dylib_symbol_pointers
     }.

decode_s_flags(Flags) ->
    {decode_section_type(Flags),
     decode_section_attr(Flags)}.

decode_section_type(Flags) ->
    maps:get(Flags band ?SECTION_TYPE, section_type()).

decode_section_attr(Flags) ->
    lists:append(
      [decode_flag(Flags,?S_ATTR_PURE_INSTRUCTIONS, pure_instructions),
       decode_flag(Flags,?S_ATTR_NO_TOC, no_toc),
       decode_flag(Flags,?S_ATTR_STRIP_STATIC_SYMS, strip_static_syms),
       decode_flag(Flags,?S_ATTR_NO_DEAD_STRIP, no_dead_strip),
       decode_flag(Flags,?S_ATTR_LIVE_SUPPORT, live_support),
       decode_flag(Flags,?S_ATTR_SELF_MODIFYING_CODE,self_modifying_code),
       decode_flag(Flags,?S_ATTR_SOME_INSTRUCTIONS,some_instructions),
       decode_flag(Flags,?S_ATTR_EXT_RELOC, ext_reloc),
       decode_flag(Flags,?S_ATTR_LOC_RELOC, loc_reloc)
      ]).

-ifdef(not_used).
decode_string16(Data) ->
    lists:takewhile(fun(X) -> X /= 0 end, binary_to_list(Data)).
-endif.

decode_vm_prot(Flags) ->
    lists:append(
      [decode_flag(Flags,?VM_PROT_READ, read),
       decode_flag(Flags,?VM_PROT_WRITE,write),
       decode_flag(Flags,?VM_PROT_EXECUTE,execute),
       decode_flag(Flags,?VM_PROT_NO_CHANGE, no_change),
       decode_flag(Flags,?VM_PROT_COPY, copy)]).

decode_sg_flags(Flags) ->
    lists:append(
      [decode_flag(Flags,?SG_HIGHVM, highvm),
       decode_flag(Flags,?SG_FVMLIB, fvmlib),
       decode_flag(Flags,?SG_NORELOC, noreloc),
       decode_flag(Flags,?SG_PROTECTED_VERSION_1, protected_version_1)]).

%% check if this is a MACHO file
ident(File) ->
    case obj_gfile:open(File,[read,binary]) of
	{ok,Gf} ->
	    Res = dec_ident(Gf),
	    obj_gfile:close(Gf), %% not really needed (garbage collected)
	    Res;
	Error -> Error
    end.

load_section(M, #section { offset=Offset, size=Size}) ->
    {ok,Bin} = obj_gfile:read(M#macho.handle, Offset, Size),
    Bin;
load_section(M, #section_64 { offset=Offset, size=Size}) ->
    {ok,Bin} = obj_gfile:read(M#macho.handle, Offset, Size),
    Bin.
    

load_section_by_name(M, Name) ->
    load_section_by_name_(M, M#macho.commands, Name).

load_section_by_name_(M, [S=#segment_command{}|Cmds], Name) ->
    case lists:keyfind(Name, #section.sectname, S#segment_command.sections) of
	false ->
	    load_section_by_name_(M, Cmds, Name);
	Section ->
	    {value,{Section,load_section(M, Section)}}
    end;
load_section_by_name_(M, [S=#segment_command_64{}|Cmds], Name) ->
    case lists:keyfind(Name, #section_64.sectname, 
		       S#segment_command_64.sections) of
	false ->
	    load_section_by_name_(M, Cmds, Name);
	Section ->
	    {value,{Section,load_section(M, Section)}}
    end;
load_section_by_name_(M, [_|Cmds], Name) ->
    load_section_by_name_(M, Cmds, Name);
load_section_by_name_(_M, [], _Name) ->
    false.

load(File) ->
    load(undefined,File).

load(Cpu,File) ->
    case obj_gfile:open(File, [read,binary]) of
	{ok,Gf} ->
	    %% open as long as it is used, or to the end of the process
	    case load_handle(Cpu,Gf) of
		{ok,M} ->
		    {ok,M};
		Error ->
		    obj_gfile:close(Gf),
		    Error
	    end;
	Error ->
	    Error
    end.

%% Handle is from obj_gfile: a file or a binary
load_handle(Cpu,Gf) ->
    case load_headers(Gf) of
	{ok,Hs} ->
	    if Cpu =:= all ->
		    load_all_(Gf,Hs);
	       Cpu =:= undefined ->
		    {ok,load_one_(Gf,hd(Hs))};
	       true ->
		    case lists:keyfind(Cpu,#mach_header.cputype,Hs) of
			false ->
			    {error, cpu_not_found};
			H ->
			    {ok,load_one_(Gf,H)}
		    end
	    end;
	Error ->
	    Error
    end.

%% offsets in a fat file are from where the part begins
load_one_(Gf,H) ->
    Gf1 = obj_gfile:offset(Gf,H#mach_header.offset),
    {ok,Cs} = load_commands(Gf1, H),
    #macho { handle=Gf1,hdr=H,commands=Cs}.

load_all_(Gf,Hs) ->
    {ok,[load_one_(Gf,H) || H <- Hs]}.

symbols(M) ->
    case lists:keyfind(symtab, #symtab_command.cmd, M#macho.commands) of
	false -> [];
	#symtab_command{symbols=Symbols} -> Symbols
    end.

%%
%% Load all macho code segments
%%
load_segments(M) ->
    load_segments_(M, M#macho.commands, []).

load_segments_(M, [S=#segment_command_64{}|Cmds], Acc) ->
    case lists:member(execute, S#segment_command_64.initprot) of
	true ->
	    Acc1 = load_sections_(M,S#segment_command_64.sections, Acc),
	    load_segments_(M, Cmds, Acc1);
	false ->
	    load_segments_(M, Cmds, Acc)
    end;
load_segments_(M, [S=#segment_command{}|Cmds], Acc) ->
    case lists:member(execute, S#segment_command.initprot) of
	true ->
	    Acc1 = load_sections_(M,S#segment_command.sections, Acc),
	    load_segments_(M, Cmds, Acc1);
	false ->
	    load_segments_(M, Cmds, Acc)
    end;
load_segments_(M, [_|Cmds], Acc) ->
    load_segments_(M, Cmds, Acc);
load_segments_(M, [], Acc) ->
    H = M#macho.hdr,
    {ok,H#mach_header.cputype,
     lookup_symbol_value(M, "_main"),  %% change this to "start" later
     lists:keysort(1, Acc)}.

%% load sections with code in them
load_sections_(M,[S=#section {flags={_Type,Attr} }|Sections], Acc) ->
    case lists:member(pure_instructions, Attr) orelse
	lists:member(some_instructions, Attr) of
	true ->
	    case load_section_by_name(M, S#section.sectname) of
		{value,{S1,Bin}} ->
		    io:format("Loaded section: ~s, addr=0x~8.16.0B size=~w\n", 
			      [S1#section.sectname,
			       S1#section.addr,
			       size(Bin)]),
		    load_sections_(M, Sections,
			      [{S1#section.addr,Bin}|Acc]);
		false ->
		    load_sections_(M, Sections, Acc)
	    end;
	false ->
	    load_sections_(M, Sections, Acc)
    end;
load_sections_(M,[S=#section_64 {flags={_Type,Attr} }|Sections], Acc) ->
    case lists:member(pure_instructions, Attr) orelse
	 lists:member(some_instructions, Attr) of
	true ->
	    case load_section_by_name(M, S#section_64.sectname) of
		{value,{S1,Bin}} ->
		    io:format("Loaded section: ~s,  addr=0x~16.16.0B size=~w\n", 
			      [S1#section_64.sectname,
			       S1#section_64.addr,
			       size(Bin)]),
		    load_sections_(M, Sections,
			      [{S1#section_64.addr,Bin}|Acc]);
		false ->
		    load_sections_(M, Sections, Acc)
	    end;
	false ->
	    load_sections_(M, Sections, Acc)
    end;
load_sections_(_M,[], Acc) ->
    Acc.
