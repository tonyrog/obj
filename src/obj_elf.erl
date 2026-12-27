%%% File    : obj_elf.erl
%%% Author  : Tony Rogvall <tony@localhost.localdomain>
%%% Description : Elf library processing
%%% Created : 19 May 2002 by Tony Rogvall <tony@localhost.localdomain>

-module(obj_elf).

-include("../include/obj_elf.hrl").

-define(record_to_list(Record, R),
	record_to_list(Record, record_info(fields, Record), (R))).

-export([ident/1]).
-export([load/1, load_binary/1]).
-export([program_table/1, symbols/1]).
-export([dump/1]).
-export([load_segments/1]).
-export([load_section_by_index/2]).
-export([symbol_find/2]).
-export([symbol_lookup/4]).
-export([rel_lookup/2]).
-export([elf_lookup/6]).
-compile(export_all).

%% -define(debug, true).

-ifdef(debug).
-define(dbg(Fmt,Args), io:format(Fmt, Args)).
-else.
-define(dbg(Fmt,Args), ok).
-endif.


elf_dec_enum(Value, Table) ->
    case lists:keysearch(Value, 1, Table) of
	{value,{_,Enum}} -> Enum;
	false -> Value
    end.

elf_dec_flags(Value, Table) ->
    elf_dec_flags(Value, Table,0,[]).

elf_dec_flags(0, _Table, _I, Fs) -> 
    Fs;
elf_dec_flags(Value, Table, I, Fs) ->
    if (Value band 1) == 1 ->
	    Bit = (1 bsl I),
	    case lists:keysearch(Bit, 1, Table) of
		{value,{_,F}} ->
		    elf_dec_flags(Value bsr 1,Table,I+1,[F|Fs]);
		false ->
		    elf_dec_flags(Value bsr 1,Table,I+1,[Bit|Fs])
	    end;
       true ->
	    elf_dec_flags(Value bsr 1,Table,I+1,Fs)
    end.
	    

%% map Fun over binaries entities of size EntSize 
%% Use EntNum > 0 for fixed number or any until binary runs out
binmap(_Fun,_EntSize, 0, _Bin)     -> [];
binmap(_Fun,_EntSize, any, <<>>) -> [];
binmap(Fun,EntSize, EntNum, Bin0) ->
    <<Bin:EntSize/binary, Bin1/binary>> = Bin0,
    EntNum1 = if EntNum == any -> EntNum;
		 true -> EntNum-1
	      end,
    [Fun(Bin) | binmap(Fun,EntSize, EntNum1, Bin1)].

%%
%% map Fun over a file from where it was located
%% until EntNum == 0 or eof when EntNum==any
%%
-ifdef(not_used).
fdmap(_Fun,_EntSize, 0, _Fd)      -> [];
fdmap(Fun,EntSize, EntNum, Fd) ->
    case file:read(Fd, EntSize) of
	{ok,Bin} ->
	    EntNum1 = if EntNum == any -> EntNum;
			 true -> EntNum-1
		      end,
	    [Fun(Bin)|fdmap(Fun,EntSize, EntNum1, Fd)];
	eof when EntNum == any ->
	    []
    end.
-endif.
	    

elf_ehdr_ident(Bin) ->
    case Bin of
	<<?ELFMAG0,?ELFMAG1,?ELFMAG2,?ELFMAG3,
	 EI_CLASS, EI_DATA, ?EV_CURRENT, _EI_OSABI,
	 _EI_ABIVERSION, _EI_PAD, _, _, _, _, _, _, _/binary>> ->
	    Class = if EI_CLASS == ?ELFCLASS32 -> 32;
		       EI_CLASS == ?ELFCLASS64 -> 64;
		       EI_CLASS == ?ELFCLASSNONE -> 0
		    end,
	    Data = if EI_DATA == ?ELFDATA2LSB -> little;
		      EI_DATA == ?ELFDATA2MSB -> big;
		      EI_DATA == ?ELFDATANONE -> none
		   end,
	    {ok, [Class,Data]};
	_ ->
	    {error, bad_magic}
    end.
    
elf_ehdr(Bin) ->
    case elf_ehdr_ident(Bin) of
	{ok,EI_IDENT} ->
	    EHdr = elf_dec_ehdr(EI_IDENT,Bin),
	    {ok,EHdr#elf_ehdr { e_ident = EI_IDENT }};
	Error -> 
	    Error
    end.

%%
%% decode the Elf_EHdr
%%
elf_dec_ehdr(Ident,Bin) ->
    case Ident of
	[32,little|_] ->
	    <<?ELF32_HDR(E_ident,E_type,E_machine,
			 E_version,E_entry,E_phoff,
			 E_shoff,E_flags,E_ehsize,
			 E_phentsize,E_phnum,E_shentsize,
			 E_shnum,E_shstrndx,little), _/binary>> = Bin;
	[32,big|_] ->
	    <<?ELF32_HDR(E_ident,E_type,E_machine,
			 E_version,E_entry,E_phoff,
			 E_shoff,E_flags,E_ehsize,
			 E_phentsize,E_phnum,E_shentsize,
			 E_shnum,E_shstrndx,big), _/binary>> = Bin;
	[64,little|_] ->
	    <<?ELF64_HDR(E_ident,E_type,E_machine,
			 E_version,E_entry,E_phoff,
			 E_shoff,E_flags,E_ehsize,
			 E_phentsize,E_phnum,E_shentsize,
			 E_shnum,E_shstrndx,little), _/binary>> = Bin;
	[64,big|_] ->
	    <<?ELF64_HDR(E_ident,E_type,E_machine,
			 E_version,E_entry,E_phoff,
			 E_shoff,E_flags,E_ehsize,
			 E_phentsize,E_phnum,E_shentsize,
			 E_shnum,E_shstrndx,big), _/binary>> = Bin
    end,
    #elf_ehdr { e_ident   = E_ident,
		e_type    = elf_dec_enum(E_type,e_type()),
		e_machine = elf_dec_enum(E_machine,e_machine()),
		e_version = E_version,
		e_entry   = E_entry,
		e_phoff   = E_phoff,
		e_shoff   = E_shoff,
		e_flags   = E_flags,
		e_ehsize  = E_ehsize,
		e_phentsize = E_phentsize,
		e_phnum     = E_phnum,
		e_shentsize = E_shentsize,
		e_shnum     = E_shnum,
		e_shstrndx  = E_shstrndx }.


e_type() ->
    [
     {?ET_NONE, none},
     {?ET_REL, rel},
     {?ET_EXEC, exec},
     {?ET_DYN,  dyn},
     {?ET_CORE, core}
    ].

e_machine() ->
    [
     {?EM_NONE,  none },
     {?EM_M32,   m32 },
     {?EM_SPARC, sparc },
     {?EM_386,   i386 },
     {?EM_68K,   m68k },
     {?EM_88K,   m88k },
     {?EM_860,   i860 },
     {?EM_MIPS,  mips },
     {?EM_S370,  s370 },
     {?EM_MIPS_RS3_LE, mips_rs3_le },
     {?EM_PARISC, parisc },
     {?EM_VPP500, vpp500 },
     {?EM_SPARC32PLUS, sparc32plus },
     {?EM_960, i960 },
     {?EM_PPC, ppc },
     {?EM_PPC64,ppc64 },
     {?EM_S390, s390 },
     {?EM_V800, v800 },
     {?EM_FR20, fr20 },
     {?EM_RH32, rh32 },
     {?EM_RCE,  rce },
     {?EM_ARM,  arm },
     {?EM_FAKE_ALPHA, fake_alpha },
     {?EM_SH, sh },
     {?EM_SPARCV9, sparcv9 },
     {?EM_TRICORE, tricore },
     {?EM_ARC, arc },
     {?EM_H8_300, h8_300 },
     {?EM_H8_300H, h8_300h },
     {?EM_H8S, h8s },
     {?EM_H8_500, h8_500 },
     {?EM_IA_64, ia_64 },
     {?EM_MIPS_X, mips_x },
     {?EM_COLDFIRE, coldfire },
     {?EM_68HC12, m68hc12 },
     {?EM_MMA, mma },
     {?EM_PCP, pcp },
     {?EM_NCPU, ncpu },
     {?EM_NDR1, ndr1 },
     {?EM_STARCORE, starcore },
     {?EM_ME16, me16 },
     {?EM_ST100, st100 },
     {?EM_TINYJ, tinyj },
     {?EM_X86_64, x86_64 },
     {?EM_PDSP, pdsp },
     {?EM_FX66, fx66 },
     {?EM_ST9PLUS, st9plus },
     {?EM_ST7, st7 },
     {?EM_68HC16, m68hc16 },
     {?EM_68HC11, m68hc11 },
     {?EM_68HC08, m68hc08 },
     {?EM_68HC05, m68hc05 },
     {?EM_SVX, svx },
     {?EM_AT19, at19 },
     {?EM_VAX, vax },
     {?EM_CRIS, cris },
     {?EM_JAVELIN, javelin },
     {?EM_FIREPATH, firepath },
     {?EM_ZSP, zsp },
     {?EM_MMIX, mmix },
     {?EM_HUANY, huany },
     {?EM_PRISM, prism },
     {?EM_AVR, avr },
     {?EM_FR30, fr30 },
     {?EM_D10V, d10v },
     {?EM_D30V, d30v },
     {?EM_V850, v850 },
     {?EM_M32R, m32r },
     {?EM_MN10300, mn10300 },
     {?EM_MN10200, mn10200 },
     {?EM_PJ, pj },
     {?EM_OPENRISC, openrisc },
     {?EM_ARC_A5, arc_a5 },
     {?EM_XTENSA, xtensa },
     {?EM_AARCH64, aarch64 },
     {?EM_RISCV, riscv },
     {?EM_ALPHA, alpha }
     ].


%%
%% Elf_Shdr
%%
elf_dec_shdr(Bin, EHdr) ->
    case EHdr#elf_ehdr.e_ident of
	[32,little|_] ->
	    <<?ELF32_SHDR(Sh_name,Sh_type,Sh_flags,Sh_addr,Sh_offset,
			  Sh_size, Sh_link, Sh_info, 
			  Sh_addralign, Sh_entsize, little),_/binary>>=Bin;
	[32,big|_] ->
	    <<?ELF32_SHDR(Sh_name,Sh_type,Sh_flags,Sh_addr,Sh_offset,
			  Sh_size, Sh_link, Sh_info, 
			  Sh_addralign, Sh_entsize, big), _/binary>> = Bin;
	[64,little|_] ->
	    <<?ELF64_SHDR(Sh_name,Sh_type,Sh_flags,Sh_addr,Sh_offset,
			  Sh_size, Sh_link, Sh_info, 
			  Sh_addralign, Sh_entsize, little),_/binary>>=Bin;
	[64,big|_] ->
	    <<?ELF64_SHDR(Sh_name,Sh_type,Sh_flags,Sh_addr,Sh_offset,
			  Sh_size, Sh_link, Sh_info, 
			  Sh_addralign, Sh_entsize, big), _/binary>> = Bin
    end,
    SH = #elf_shdr { sh_name   = Sh_name,
		     sh_type   = elf_dec_enum(Sh_type, sh_type()),
		     sh_flags  = elf_dec_flags(Sh_flags, sh_flags()),
		     sh_addr   = Sh_addr,
		     sh_offset = Sh_offset,
		     sh_size   = Sh_size,
		     sh_link   = Sh_link,
		     sh_info   = Sh_info,
		     sh_addralign = Sh_addralign,
		     sh_entsize = Sh_entsize },
    ?dbg("elf_dec_shdr: ~p\n", [?record_to_list(elf_shdr, SH)]),
    SH.
    

sh_type() ->
    [
     { ?SHT_NULL, null },
     { ?SHT_PROGBITS, progbits },
     { ?SHT_SYMTAB, symtab },
     { ?SHT_STRTAB, strtab },
     { ?SHT_RELA, rela },
     { ?SHT_HASH, hash },
     { ?SHT_DYNAMIC, dynamic },
     { ?SHT_NOTE, note },
     { ?SHT_NOBITS, nobits },
     { ?SHT_REL, rel },
     { ?SHT_SHLIB, shlib },
     { ?SHT_DYNSYM, dynsym },
     { ?SHT_INIT_ARRAY, init_array },
     { ?SHT_FINI_ARRAY, fini_array },
     { ?SHT_PREINIT_ARRAY, preinit_array },
     { ?SHT_GROUP, group },
     { ?SHT_SYMTAB_SHNDX, symtab_shndx },
     { ?SHT_NUM, num },
     { ?SHT_LOOS, loos },
     { ?SHT_GNU_LIBLIST, gnu_liblist },
     { ?SHT_CHECKSUM, checksum },
     { ?SHT_LOSUNW, losunw },
     { ?SHT_SUNW_move, sunw_move },
     { ?SHT_SUNW_COMDAT, sunw_comdat },
     { ?SHT_SUNW_syminfo, sunw_syminfo },
     { ?SHT_GNU_verdef, gnu_verdef },
     { ?SHT_GNU_verneed, gnu_verneed },
     { ?SHT_GNU_versym, gnu_versym },
     { ?SHT_HISUNW, hisunw },
     { ?SHT_HIOS, hios },
     { ?SHT_LOPROC, loproc },
     { ?SHT_HIPROC, hiproc },
     { ?SHT_LOUSER, louser },
     { ?SHT_HIUSER, hiuser } ].

sh_flags() ->
    [
     { ?SHF_WRITE, write },
     { ?SHF_ALLOC, alloc },
     { ?SHF_EXECINSTR, execinstr },
     { ?SHF_MERGE, merge },
     { ?SHF_STRINGS, strings },
     { ?SHF_INFO_LINK, info_link },
     { ?SHF_LINK_ORDER, link_order },
     { ?SHF_OS_NONCONFORMING, os_nonconforming },
     { ?SHF_GROUP, group },
     { ?SHF_TLS, tls }
     ].

%%
%% Elf_Sym
%%
elf_dec_sym(Bin,EHdr) ->
    case EHdr#elf_ehdr.e_ident of
	[32,little|_] ->
	    <<?ELF32_SYM(St_name,St_value,St_size,St_info,St_other,St_index,
			 little), _/binary>> = Bin;
	[32,big|_] ->
	    <<?ELF32_SYM(St_name,St_value,St_size,St_info,St_other,St_index,
			 big), _/binary>> = Bin;
	[64,little|_] ->
	    <<?ELF64_SYM(St_name,St_value,St_size,St_info,St_other,St_index,
			 little), _/binary>> = Bin;
	[64,big|_] ->
	    <<?ELF64_SYM(St_name,St_value,St_size,St_info,St_other,St_index,
			 big), _/binary>> = Bin
    end,
    #elf_sym { st_name  = St_name,
	       st_value = St_value,
	       st_size  = St_size,
	       st_info  = {elf_dec_enum(?ELF32_ST_BIND(St_info),
					st_info_bind()),
			   elf_dec_enum(?ELF32_ST_TYPE(St_info),
					st_info_type())},
	       st_other = St_other,
	       st_shndx = St_shndx }.

st_info_bind() ->
    [
     { ?STB_LOCAL, local },
     { ?STB_GLOBAL, global },
     { ?STB_WEAK, weak }
    ].

st_info_type() ->
    [
     { ?STT_NOTYPE, notype },
     { ?STT_OBJECT, object },
     { ?STT_FUNC, func },
     { ?STT_SECTION, section },
     { ?STT_FILE, file },
     { ?STT_COMMON, common },
     { ?STT_TLS, tls }
    ].

%%
%% Elf_Syminfo
%%
-ifdef(not_used).
elf_dec_syminfo(Bin,EHdr) ->
    case EHdr#elf_ehdr.e_ident of
	[32,little|_] ->
	    <<?ELF32_SYMINFO(Si_boundto,Si_flags,
			     little), _/binary>> = Bin;
	[32,big|_] ->
	    <<?ELF32_SYMINFO(Si_boundto,Si_flags,
			     big), _/binary>> = Bin;
	[64,little|_] ->
	    <<?ELF64_SYMINFO(Si_boundto,Si_flags,
			     little), _/binary>> = Bin;
	[64,big|_] ->
	    <<?ELF64_SYMINFO(Si_boundto,Si_flags,
			     big), _/binary>> = Bin
    end,
    #elf_syminfo { si_boundto  = Si_boundto,
		   si_flags    = Si_flags }.
-endif.
%%
%% Elf_Rel
%%
elf_dec_rel(Bin,EHdr) ->
    case EHdr#elf_ehdr.e_ident of
	[32,little|_] ->
	    <<?ELF32_REL(R_offst,R_info,
			     little), _/binary>> = Bin;
	[32,big|_] ->
	    <<?ELF32_REL(R_offst,R_info,
			     big), _/binary>> = Bin;
	[64,little|_] ->
	    <<?ELF64_REL(R_offst,R_info,
			     little), _/binary>> = Bin;
	[64,big|_] ->
	    <<?ELF64_REL(R_offst,R_info,
			     big), _/binary>> = Bin
    end,
    #elf_rel { r_offset = R_offset,
	       r_info   = R_info }.


%%
%% Elf_RelA
%%
-ifdef(not_used).
elf_dec_rela(Bin,EHdr) ->
    case EHdr#elf_ehdr.e_ident of
	[32,little|_] ->
	    <<?ELF32_RELA(R_offst,R_info,R_addend,
			     little), _/binary>> = Bin;
	[32,big|_] ->
	    <<?ELF32_RELA(R_offst,R_info,R_addend,
			     big), _/binary>> = Bin;
	[64,little|_] ->
	    <<?ELF64_RELA(R_offst,R_info,R_addend,
			     little), _/binary>> = Bin;
	[64,big|_] ->
	    <<?ELF64_RELA(R_offst,R_info,R_addend,
			     big), _/binary>> = Bin
    end,
    #elf_rela { r_offset = R_offset,
		r_info   = R_info,
		r_addend = R_addend }.
-endif.


section_table(EHdr, Bin) ->
    ?dbg("section_table: ~p\n", [?record_to_list(elf_ehdr, EHdr)]),
    Offset  = EHdr#elf_ehdr.e_shoff,
    <<_:Offset/binary, Bin0/binary>> = Bin,
    ?dbg("section_table: |bin|=~w, |bin1|=~w\n", 
	      [byte_size(Bin), byte_size(Bin0)]),
%%    [ elf_dec_shdr(Ent,EHdr) || 
%%	<<Ent:(EHdr#elf_ehdr.e_shentsize)/binary>> <= Bin0 ].
    binmap(fun(Ent) -> elf_dec_shdr(Ent,EHdr) end,
	   EHdr#elf_ehdr.e_shentsize,
	   EHdr#elf_ehdr.e_shnum,
	   Bin0).


%% Elf_Phdr: what is loaded in memory
program_table(#elf{ehdr=#elf_ehdr{e_phnum=0}}) -> [];
program_table(#elf{ehdr=EHdr,bin=Bin}) ->
    Offset = EHdr#elf_ehdr.e_phoff,
    <<_:Offset/binary, Bin0/binary>> = Bin,
    binmap(fun(Ent) -> elf_dec_phdr(Ent,EHdr) end,
	   EHdr#elf_ehdr.e_phentsize,
	   EHdr#elf_ehdr.e_phnum,
	   Bin0).

elf_dec_phdr(Bin, EHdr) ->
    case EHdr#elf_ehdr.e_ident of
	[32,little|_] ->
	    <<?ELF32_PHDR(P_type,P_offset,P_vaddr,P_filesz,
			  P_memsz,P_flags,P_align,little),_/binary>> = Bin;
	[32,big|_] ->
	    <<?ELF32_PHDR(P_type,P_offset,P_vaddr,P_filesz,
			  P_memsz,P_flags,P_align,big),_/binary>> = Bin;
	[64,little|_] ->
	    <<?ELF64_PHDR(P_type,P_offset,P_vaddr,P_filesz,
			  P_memsz,P_flags,P_align,little),_/binary>> = Bin;
	[64,big|_] ->
	    <<?ELF64_PHDR(P_type,P_offset,P_vaddr,P_filesz,
			  P_memsz,P_flags,P_align,big),_/binary>> = Bin
    end,
    #elf_phdr { p_type = elf_dec_enum(P_type, [{?PT_LOAD,load}]),
		p_offset = P_offset,
		p_vaddr  = P_vaddr,
		p_paddr  = P_paddr,
		p_filesz = P_filesz,
		p_memsz  = P_memsz,
		p_flags  = elf_dec_flags(P_flags, [{?PF_X,execute},
						   {?PF_W,write},{?PF_R,read}]),
		p_align  = P_align }.

%% the symbols in .symtab, or the dynamic ones when it has been stripped
symbols(#elf{symbols=[]} = Elf) ->
    case {load_section_by_name(Elf, ".dynsym"),
	  load_section_by_name(Elf, ".dynstr")} of
	{{value,{SHdr,Bin}}, {value,{_,StrTab}}} ->
	    [S#elf_sym { st_name = elfstr(S#elf_sym.st_name, StrTab) } ||
		S <- symbol_table(Elf#elf.ehdr, SHdr, Bin)];
	_ -> []
    end;
symbols(#elf{symbols=Symbols}) -> Symbols.

symbol_table(EHdr, SHdr, Bin) ->
    ?dbg("symbol_table: ~p\n", [?record_to_list(elf_ehdr, EHdr)]),
    binmap(fun(Ent) -> elf_dec_sym(Ent,EHdr) end,
	   SHdr#elf_shdr.sh_entsize,
	   any,
	   Bin).

symbol_find(Elf, Name) ->
    lists:keysearch(Name, #elf_sym.st_name, Elf#elf.symbols).

-ifdef(not_used).
symbol_lookup(Elf, Value) ->
    symbol_lookup(Elf, Value, any, any).
-endif.

symbol_lookup(Elf, Value, Bind, Type) ->
    sym_lookup(Elf#elf.symbols, Value, Bind, Type).

sym_lookup([Sym|Syms], Value, Bind, Type) ->
    if Sym#elf_sym.st_value == Value ->
	    {Bind0,Type0} = Sym#elf_sym.st_info,
	    if 
		Bind0 == Bind, Type0 == Type -> {value,Sym};
		Bind == any,  Type0 == Type  -> {value,Sym};
		Bind0 == Bind, Type == any   -> {value,Sym};
		Bind == any, Type == any     -> {value,Sym};
		true -> sym_lookup(Syms, Value, Bind, Type)
	    end;
       true ->
	    sym_lookup(Syms, Value, Bind, Type)
    end;
sym_lookup([], _Value, _Bind, _Type) ->
    false.



symbol(Elf,Num) ->
    lists:nth(Num+1, Elf#elf.symbols).
    
load_section(SH, Bin) ->
    ?dbg("load_section: ~p\n", [?record_to_list(elf_shdr,SH)]),
    Offset = SH#elf_shdr.sh_offset,
    Size   = SH#elf_shdr.sh_size,
    <<_:Offset/binary, Section:Size/binary, _/binary>> = Bin,
    Section.    

load_section_by_name(Elf, Name) ->
    %% EHdr = Elf#elf.ehdr,
    case lists:keysearch(Name, #elf_shdr.sh_name, Elf#elf.shtable) of
	false -> false;
	{value, SH} -> 
	    Bin = load_section(SH, Elf#elf.bin),
	    {value,{SH,Bin}}
    end.

load_section_by_index(Elf, Ix) ->
    if Ix < 0 -> false;
       Ix >= length(Elf#elf.shtable) -> false;
       true ->
	    SH = lists:nth(Ix+1, Elf#elf.shtable),
	    Bin = load_section(SH, Elf#elf.bin),
	    {value,{SH,Bin}}
    end.

%% load ALL segments
load_segments(E) ->
    segments_(E, E#elf.shtable, []).

segments_(E, [SH0|SHTab], Acc) ->
    case lists:member(execinstr, SH0#elf_shdr.sh_flags) of
	true ->
	    case load_section_by_name(E, SH0#elf_shdr.sh_name) of
		{value,{SH,Bin}} ->
		    ?dbg("Loaded section: ~s,  addr=0x~4.16.0B size=~w\n", 
			 [SH#elf_shdr.sh_name, SH#elf_shdr.sh_addr,
			  size(Bin)]),
		    segments_(E, SHTab, [{SH#elf_shdr.sh_addr, Bin}|Acc]);
		false ->
		    segments_(E, SHTab, Acc)
	    end;
	false ->
	    segments_(E, SHTab, Acc)
    end;
segments_(E, [], Acc) ->
    EH = E#elf.ehdr,
    {ok,EH#elf_ehdr.e_machine,EH#elf_ehdr.e_entry,lists:keysort(1, Acc)}.
    

load_symbols(Elf) ->
    EHdr = Elf#elf.ehdr,
    case load_section_by_name(Elf, ".symtab") of
	false -> [];
	{value,{SHdr,Bin}} ->
	    symbol_table(EHdr,SHdr,Bin)
    end.

%% Get an elf string from string table
elfstr(Ix, Table) ->
    <<_:Ix/binary, T/binary>> = Table,
    cstr(T).

%% Read A C-String in a binary
cstr(<<0,_/binary>>) ->  [];
cstr(<<C, T/binary>>) -> [C|cstr(T)];
cstr(<<>>) -> [].

%% Load relocation table for code
rel_table(EHdr, SHdr, Bin) ->
    ?dbg("rel_table: ~p\n", [?record_to_list(elf_ehdr, EHdr)]),
    binmap(fun(Ent) -> elf_dec_rel(Ent,EHdr) end,
	   SHdr#elf_shdr.sh_entsize,
	   any,
	   Bin).
		   
load_rel(Elf, Name) ->
    EHdr = Elf#elf.ehdr,
    case load_section_by_name(Elf, Name) of
	false -> [];
	{value,{SHdr,Bin}} ->
	    rel_table(EHdr,SHdr,Bin)
    end.


print_sections(Elf) ->
    lists:foreach(fun(SH) ->
			  io:format("~p\n", [SH])
		  end, Elf#elf.shtable).

print_symbols(Elf,Bind,Type) ->
    lists:foreach(fun(S) ->
			  {Bind0,Type0} = S#elf_sym.st_info,
			  if
			      Bind0 == Bind, Type0 == Type;
			      Bind == any,  Type0 == Type;
			      Bind0 == Bind, Type == any;
			      Bind == any, Type == any ->
				  io:format("~p\n", [S]);
			      true ->
				  ok
			  end
		  end, Elf#elf.symbols).

print_ehdr(Elf) ->	    
    io:format("~p\n", [Elf#elf.ehdr]).

print_rel(Elf) ->
    lists:foreach(fun(R) ->
			  Offs = R#elf_rel.r_offset,
			  Sym  = ?ELF32_R_SYM(R#elf_rel.r_info),
			  Type = ?ELF32_R_TYPE(R#elf_rel.r_info),
			  S = symbol(Elf,Sym),
			  T = elf_dec_enum(Type, st_info_type()),
			  io:format("rel: offs=~p, sym=~s(~p), type=~p(~p)\n",
				    [Offs,S#elf_sym.st_name,
				     Sym,T,Type])
		  end, Elf#elf.reltab).


rel_lookup(Elf, Offset) ->
    lists:keysearch(Offset, #elf_rel.r_offset, Elf#elf.reltab).

%%
%% elf_lookup:
%%   Elf        elf structure
%%   Address    instruction start address
%%   Len        length of instruction
%%   Offs       offset from Address start
%%   Val        value as found i.e rel,offs etc
%%   Type       type of object wanted
elf_lookup(_Elf, Address, Len, Offs, Val, Type) ->
    case Type of
	func ->
	    _X = Address;
	rel ->
	    _X = Address + Len + Val;
	offs ->
	    _X = Address + Offs
    end.


%%
%% Lookup symbol from offset in the rel section
%%
r_symbol(Elf, Offs) ->
    case rel_lookup(Elf, Offs) of
	false -> false;
	{value,Rel0} ->
	    ?dbg("r_symbol: rel=~p\n", [Rel0]),
	    SymIx  = ?ELF32_R_SYM(Rel0#elf_rel.r_info),
	    Sym0 = symbol(Elf,SymIx),
	    Sym0#elf_sym.st_name
    end.

%%
%% Lookup symbol from rel section or
%%
rel_symbol(Elf, Address, Len, Offset,Value) ->
    case (Elf#elf.ehdr)#elf_ehdr.e_type of
	exec ->
	    case symbol_lookup(Elf, Address+Len+Value, any, func) of
		false -> false;
		{value,Sym0} -> Sym0#elf_sym.st_name
	    end;
	rel ->
	    r_symbol(Elf, Address+Offset)
    end.
	    
%%
%% Lookup symbol from rel section or by symbol value
%%
offs_symbol(Elf, Address, _Len, Offset, Value) ->
    case (Elf#elf.ehdr)#elf_ehdr.e_type of
	exec ->
	    case symbol_lookup(Elf, Value, any, object) of
		false -> false;
		{value,Sym} -> Sym#elf_sym.st_name
	    end;
	rel ->
	    %%  Address + Offset is used to lookup a rel symbol
	    r_symbol(Elf, Address+Offset)
    end.

%%
%% Lookup symbol from rel section or by symbol value
%%
disp_symbol(Elf, Address, _Len, Offset, Value) ->
    case (Elf#elf.ehdr)#elf_ehdr.e_type of
	exec ->
	    case symbol_lookup(Elf, Value, any, object) of
		false -> false;
		{value,Sym} -> Sym#elf_sym.st_name
	    end;
	rel ->
	    %%  Address + Offset is used to lookup a rel symbol
	    r_symbol(Elf, Address+Offset)
    end.

%%
%% Lookup immediate value
%%
imm_symbol(Elf, Address, _Len, Offset,Value) ->
    case (Elf#elf.ehdr)#elf_ehdr.e_type of
	exec ->
	    case symbol_lookup(Elf, Value, any, object) of
		false -> false;
		{value,Sym} -> Sym#elf_sym.st_name
	    end;
	rel ->
	    %%  Address + Offset is used to lookup a rel symbol
	    r_symbol(Elf, Address+Offset)
    end.

%%
%% Lookup function symbol
%%

func_symbol(Elf, Address, _Len, _Offset, _Value) ->
    case symbol_lookup(Elf, Address, any, func) of
	false -> false;
	{value,Sym0} -> Sym0#elf_sym.st_name
    end.

elf_symbol(Elf,Type,Address,Len,Offset,Value) ->
    case Type of
	imm  -> imm_symbol(Elf,Address,Len,Offset,Value);
	rel  -> rel_symbol(Elf,Address,Len,Offset,Value);
	offs -> offs_symbol(Elf,Address,Len,Offset,Value);
	func -> func_symbol(Elf,Address,Len,Offset,Value);
	disp -> disp_symbol(Elf,Address,Len,Offset,Value);
	_ -> false
    end.

%% check if this is a ELF file
ident(File) ->
    case file:open(File,[read,binary]) of
	{ok,Fd} ->
	    Res = file:read(Fd, 16),
	    file:close(Fd),
	    case Res of
		{ok,Bin} ->
		    elf_ehdr_ident(Bin);
		Error ->
		    Error
	    end;
	Error -> Error
    end.
	    
    
load(File) ->
    case file:read_file(File) of
	{ok, Bin} -> load_binary(Bin);
	Error -> Error
    end.

load_binary(Bin) ->
    case elf_ehdr(Bin) of
	{ok,EHdr} ->
	    Elf = 
		case EHdr#elf_ehdr.e_shnum of
		    0 ->
			#elf { bin       = Bin,
			       ehdr      = EHdr,
			       shtable   = [],
			       shstrtab  = []
			     };
		    _ ->
			SHTable = section_table(EHdr, Bin),
			SHStr = lists:nth(EHdr#elf_ehdr.e_shstrndx+1, SHTable),
			ShStrTab = load_section(SHStr, Bin),
			%% resolve section header names
			SHTable1 = lists:map(fun(SH) ->
					       Ix   = SH#elf_shdr.sh_name,
					       Name = elfstr(Ix, ShStrTab),
					       SH#elf_shdr { sh_name = Name }
				       end, SHTable),
			#elf { bin       = Bin,
			       ehdr      = EHdr,
			       shtable   = SHTable1,
			       shstrtab  = ShStrTab
			     }
		end,
	    Symbols = load_symbols(Elf),
	    Elf1 =
		case load_section_by_name(Elf,".strtab") of
		    {value,{_SHdr,StrTab}} ->
			Symbols1 =
			    lists:map(fun(S) ->
					Ix= S#elf_sym.st_name,
					Name = elfstr(Ix, StrTab),
					S#elf_sym { st_name = Name }
				end, Symbols),
			Elf#elf { symbols = Symbols1, strtab = StrTab};
		    false  ->
			Elf#elf { symbols = Symbols }
		end,
	    RelTab = load_rel(Elf1, ".rel.text"),
	    Elf2 = Elf1#elf {reltab = RelTab },
	    {ok,Elf2};
	Error ->
	    Error
    end.

dump(File) ->
    case load(File) of
	{ok,Elf} ->
	    print_ehdr(Elf),
	    print_sections(Elf),
	    print_symbols(Elf,any,any),
	    print_rel(Elf);
	Error ->
	    Error
    end.

dump_symbols(Filename) ->
    case load(Filename) of
	{ok,Elf} ->    
	    print_symbols(Elf,any,any);
	Error ->
	    Error
    end.

dump_functions(File) ->
    case load(File) of
	{ok,Elf} ->    
	    print_symbols(Elf,any,func);
	Error ->
	    Error
    end.

record_to_list(Record, Fields, R) ->
    {Record, record_to_list_(Fields, 2, R)}.

record_to_list_([Name|Names], I, R) ->
    [{Name,element(I, R)} | record_to_list_(Names, I+1, R)];
record_to_list_([], _I, _R) ->
    [].
