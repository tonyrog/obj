%%% @author Tony Rogvall <tony@rogvall.se>
%%% @copyright (C) 2026, Tony Rogvall
%%% @doc
%%%    Object files, the same way for all formats:
%%%
%%%    {ok,Obj} = obj:load("prog.elf"),
%%%    obj:machine(Obj), obj:entry(Obj),
%%%    obj:segments(Obj),              %% [{Addr,Binary}]
%%%    {ok,#{addr := A}} = obj:symbol(Obj, "main").
%%%
%%%    Everything else in a format is in its own module: obj_elf, obj_macho ..
%%% @end

-module(obj).

-export([load/1, load/2, load_binary/2, identify/1]).
-export([format/1, machine/1, endian/1, type/1, entry/1]).
-export([segments/1, sections/1, section/2, symbols/1, symbol/2]).

-include("../include/obj_elf.hrl").
-include("../include/obj_macho.hrl").

-export_type([obj/0, format/0, segment/0, section/0, symbol/0]).

-type format() :: elf | macho | ihex | s19 | bin.
-type segment() :: {Addr::non_neg_integer(), binary()}.
-type section() :: #{ name := string(), addr := non_neg_integer(),
		      size := non_neg_integer(),
		      flags := [alloc | write | execute] }.
%% section is the name, or undefined when the symbol is not in this file.
%% size is undefined when the format does not have it
-type symbol() :: #{ name := string(), addr := non_neg_integer(),
		     size := non_neg_integer() | undefined,
		     type := function | object | section | file | none | term(),
		     bind := local | global | weak | term(),
		     section := string() | abs | common | undefined | term() }.
-opaque obj() :: #{ format := format(), _ => _ }.
-type options() :: #{ format => format(),   %% bin has to be given
		      addr => non_neg_integer(),    %% bin: where it is, 0
		      entry => non_neg_integer(),   %% instead of what is in the file
		      machine => atom() }.  %% also which part of a fat macho

-spec load(file:name_all()) -> {ok,obj()} | {error,term()}.
load(File) -> load(File, #{}).

-spec load(file:name_all(), options()) -> {ok,obj()} | {error,term()}.
load(File, Options) ->
    case file:read_file(File) of
	{ok,Bin} -> load_binary(Bin, Options);
	Error -> Error
    end.

-spec load_binary(binary(), options()) -> {ok,obj()} | {error,term()}.
load_binary(Bin, Options) ->
    Format = case Options of
		 #{format := F} -> F;
		 _ -> identify(Bin)
	     end,
    try read(Format, Bin, Options) of
	{ok,Obj} -> {ok,maps:merge(Obj, maps:with([entry,machine], Options))};
	Error -> Error
    catch
	%% the readers match what must be there
	error:Reason -> {error,{bad_file,Format,Reason}}
    end.

-spec identify(binary()) -> format() | unknown.
identify(<<16#7f,"ELF",_/binary>>) -> elf;
identify(<<M:32,_/binary>>) when M =:= ?MH_MAGIC; M =:= ?MH_CIGAM;
				 M =:= ?MH_MAGIC_64; M =:= ?MH_CIGAM_64;
				 M =:= ?FAT_MAGIC; M =:= ?FAT_CIGAM -> macho;
identify(<<$:,A,B,_/binary>>) -> hex(A, B, ihex);
identify(<<$S,N,A,B,_/binary>>) when N >= $0, N =< $9 -> hex(A, B, s19);
identify(_) -> unknown.

hex(A, B, Format) ->
    try list_to_integer([A,B], 16) of _ -> Format catch error:_ -> unknown end.

%% The parts of an object

-spec format(obj()) -> format().
format(#{format := F}) -> F.

%% x86_32, x86_64, arm32, arm64, riscv32, riscv64 and others
-spec machine(obj()) -> atom() | integer().
machine(Obj) -> maps:get(machine, Obj, undefined).

-spec endian(obj()) -> little | big | undefined.
endian(Obj) -> maps:get(endian, Obj, undefined).

%% object is to be linked, and has no segments
-spec type(obj()) -> program | shared | object | undefined | term().
type(Obj) -> maps:get(type, Obj, undefined).

-spec entry(obj()) -> non_neg_integer() | undefined.
entry(Obj) -> maps:get(entry, Obj, undefined).

%% The memory, sorted by address and with the zeros that are not in the file
-spec segments(obj()) -> [segment()].
segments(#{segments := Segments}) -> Segments.

-spec sections(obj()) -> [section()].
sections(Obj) -> [maps:remove(data, S) || S <- maps:get(sections, Obj, [])].

-spec section(obj(), string()) -> {ok,binary()} | false.
section(Obj, Name) ->
    case [D || #{name := N, data := D} <- maps:get(sections, Obj, []), N =:= Name] of
	[Data|_] -> {ok,Data};
	[] -> false
    end.

-spec symbols(obj()) -> [symbol()].
symbols(Obj) -> maps:get(symbols, Obj, []).

%% One that is defined, and not local if there is a choice
-spec symbol(obj(), string()) -> {ok,symbol()} | false.
symbol(Obj, Name) ->
    Found = [S || #{name := N} = S <- symbols(Obj), N =:= Name],
    Defined = [S || #{section := Section} = S <- Found, Section =/= undefined],
    case [S || #{bind := Bind} = S <- Defined, Bind =/= local] ++ Defined ++ Found of
	[S|_] -> {ok,S};
	[] -> false
    end.

%% The formats

read(elf, Bin, _) ->
    case obj_elf:load_binary(Bin) of
	{ok,Elf} -> {ok,elf(Elf)};
	Error -> Error
    end;
read(macho, Bin, Options) ->
    Cpu = case maps:get(machine, Options, undefined) of
	      x86_32 -> i386;
	      arm32 -> arm;
	      M -> M
	  end,
    case obj_macho:load_handle(Cpu, obj_gfile:binary(Bin)) of
	{ok,Macho} -> {ok,macho(Macho)};
	Error -> Error
    end;
read(ihex, Bin, _) -> start(ihex, obj_ihex:load_binary(Bin));
read(s19, Bin, _) -> start(s19, obj_s19:load_binary(Bin));
read(bin, Bin, Options) ->
    Addr = maps:get(addr, Options, 0),
    {ok,#{ format => bin, entry => Addr, segments => [{Addr,Bin}] }};
read(Format, _, _) -> {error,{unknown_format,Format}}.

start(Format, {ok,Start,Segments}) ->
    {ok,#{ format => Format, entry => Start, segments => Segments }}.

%% ELF

elf(Elf=#elf{ehdr=H,bin=Bin}) ->
    [Class,Endian|_] = H#elf_ehdr.e_ident,
    Table = list_to_tuple(Elf#elf.shtable),
    #{ format => elf,
       machine => elf_machine(H#elf_ehdr.e_machine, Class),
       endian => Endian,
       type => case H#elf_ehdr.e_type of
		   exec -> program;
		   dyn -> shared;
		   rel -> object;
		   T -> T
	       end,
       entry => case H#elf_ehdr.e_type of
		    rel -> undefined;
		    _ -> H#elf_ehdr.e_entry
		end,
       segments =>
	   lists:keysort(1,
	     [{A,fill(binary:part(Bin, Offset, Size), Memory)} ||
		 #elf_phdr{p_type=load,p_vaddr=A,p_offset=Offset,
			   p_filesz=Size,p_memsz=Memory}
		     <- obj_elf:program_table(Elf), Memory > 0]),
       sections => [elf_section(S, Bin) || S <- Elf#elf.shtable,
					   S#elf_shdr.sh_type =/= null],
       symbols => [elf_symbol(S, Table) || S <- symbols_without_null(Elf)] }.

elf_machine(i386, _) -> x86_32;
elf_machine(arm, _) -> arm32;
elf_machine(aarch64, _) -> arm64;
elf_machine(riscv, 32) -> riscv32;
elf_machine(riscv, 64) -> riscv64;
elf_machine(M, _) -> M.

elf_section(#elf_shdr{sh_name=Name,sh_addr=Addr,sh_size=Size,sh_flags=Flags,
		      sh_type=Type,sh_offset=Offset}, Bin) ->
    #{ name => Name, addr => Addr, size => Size,
       flags => [F1 || {F,F1} <- [{alloc,alloc},{write,write},{execinstr,execute}],
		       lists:member(F, Flags)],
       data => case Type of
		   nobits -> <<>>;
		   _ -> binary:part(Bin, Offset, Size)
	       end }.

%% the first is always empty
symbols_without_null(Elf) ->
    case obj_elf:symbols(Elf) of
	[_|Symbols] -> Symbols;
	[] -> []
    end.

elf_symbol(#elf_sym{st_name=Name,st_value=Value,st_size=Size,st_info={Bind,Type},
		    st_shndx=Ix}, Table) ->
    #{ name => Name, addr => Value, size => Size, bind => Bind,
       type => case Type of
		   func -> function;
		   notype -> none;
		   _ -> Type
	       end,
       section => case Ix of
		      ?SHN_UNDEF -> undefined;
		      ?SHN_ABS -> abs;
		      ?SHN_COMMON -> common;
		      _ when Ix < tuple_size(Table) ->
			  (element(Ix+1, Table))#elf_shdr.sh_name;
		      _ -> Ix
		  end }.

%% Mach-O

macho(M=#macho{hdr=H,handle=Handle}) ->
    Segments = [segment(C) || C <- M#macho.commands,
			      is_record(C, segment_command) orelse
				  is_record(C, segment_command_64)],
    Sections = [macho_section(S, Prot, Handle) || {_,_,_,_,_,Prot,Ss} <- Segments,
						  S <- Ss],
    Type = case H#mach_header.filetype of
	       execute -> program;
	       dylib -> shared;
	       T -> T
	   end,
    #{ format => macho,
       machine => case H#mach_header.cputype of
		      i386 -> x86_32;
		      arm -> arm32;
		      Cpu -> Cpu
		  end,
       endian => lists:nth(2, H#mach_header.ident),
       type => Type,
       entry => macho_entry(M, Segments),
       segments =>
	   %% __PAGEZERO is there to have no memory
	   lists:keysort(1,
	     [{A,fill(data(Handle, Offset, Size), Memory)} ||
		 {_,A,Memory,Offset,Size,Prot,_} <- Segments,
		 Type =/= object, Memory > 0, Prot =/= []]),
       sections => Sections,
       symbols => [macho_symbol(S, list_to_tuple(Sections)) ||
		      S <- obj_macho:symbols(M)] }.

segment(#segment_command{segname=N,vmaddr=A,vmsize=M,fileoff=O,filesize=S,
			 initprot=P,sections=Ss}) -> {N,A,M,O,S,P,Ss};
segment(#segment_command_64{segname=N,vmaddr=A,vmsize=M,fileoff=O,filesize=S,
			    initprot=P,sections=Ss}) -> {N,A,M,O,S,P,Ss}.

%% main is an offset in the file
macho_entry(#macho{hdr=#mach_header{ident=[_,Endian|_],cputype=Cpu},commands=Cs},
	    Segments) ->
    case lists:keyfind(main, 1, Cs) of
	{main,<<Data:8/binary,_/binary>>} ->
	    Entry = binary:decode_unsigned(Data, Endian),
	    case [A + Entry - O || {_,A,_,O,S,_,_} <- Segments,
				   Entry >= O, Entry < O+S] of
		[Addr|_] -> Addr;
		[] -> undefined
	    end;
	false ->
	    %% older programs have the first values of all registers
	    case lists:keyfind(unixthread, 1, Cs) of
		{unixthread,Data} -> thread_entry(Cpu, Endian, Data);
		false -> undefined
	    end
    end.

%% flavor, count and the registers
thread_entry(i386, E, Data) -> thread_pc(1, 10, 4, E, Data);
thread_entry(x86_64, E, Data) -> thread_pc(4, 16, 8, E, Data);
thread_entry(arm, E, Data) -> thread_pc(1, 15, 4, E, Data);
thread_entry(arm64, E, Data) -> thread_pc(6, 32, 8, E, Data);
thread_entry(_, _, _) -> undefined.

thread_pc(Flavor, N, Size, Endian, <<F:4/binary,_:4/binary,Regs/binary>>) ->
    case binary:decode_unsigned(F, Endian) of
	Flavor -> binary:decode_unsigned(binary:part(Regs, N*Size, Size), Endian);
	_ -> undefined
    end.

macho_section(#section{sectname=N,segname=Seg,addr=A,size=S,offset=O,flags=F},
	      Prot, Handle) ->
    macho_section(N, Seg, A, S, O, F, Prot, Handle);
macho_section(#section_64{sectname=N,segname=Seg,addr=A,size=S,offset=O,flags=F},
	      Prot, Handle) ->
    macho_section(N, Seg, A, S, O, F, Prot, Handle).

%% offset is 0 when there is nothing in the file
macho_section(Name, Seg, Addr, Size, Offset, {_,Attr}, Prot, Handle) ->
    Code = lists:member(pure_instructions, Attr) orelse
	lists:member(some_instructions, Attr),
    #{ name => Seg ++ "," ++ Name, addr => Addr, size => Size,
       flags => [alloc] ++ [write || not Code, lists:member(write, Prot)]
	   ++ [execute || Code],
       data => case Offset of
		   0 -> <<>>;
		   _ -> data(Handle, Offset, Size)
	       end }.

macho_symbol(#nlist{n_name=N,n_type=T,n_sect=S,n_value=V}, Sections) ->
    macho_symbol(N, T, S, V, Sections);
macho_symbol(#nlist_64{n_name=N,n_type=T,n_sect=S,n_value=V}, Sections) ->
    macho_symbol(N, T, S, V, Sections).

macho_symbol(Name, Type, Sect, Value, Sections) ->
    Section = case lists:last(Type) of
		  sect when Sect >= 1, Sect =< tuple_size(Sections) ->
		      element(Sect, Sections);
		  _ -> #{}
	      end,
    #{ name => Name, addr => Value, size => undefined,
       bind => case Type of [ext|_] -> global; _ -> local end,
       type => case {lists:last(Type), Section} of
		   {sect, #{flags := Flags}} ->
		       case lists:member(execute, Flags) of
			   true -> function;
			   false -> object
		       end;
		   {T, _} when T =:= undef; T =:= abs; T =:= sect -> none;
		   {T, _} -> T
	       end,
       section => case lists:last(Type) of
		      undef when Value > 0 -> common;
		      abs -> abs;
		      _ -> maps:get(name, Section, undefined)
		  end }.

data(_, _, 0) -> <<>>;
data(Handle, Offset, Size) ->
    {ok,Data} = obj_gfile:read(Handle, Offset, Size),
    Data.

%% The memory can be larger than what is in the file, not smaller
fill(Bin, Size) when Size > byte_size(Bin) ->
    <<Bin/binary,0:(Size-byte_size(Bin))/unit:8>>;
fill(Bin, _) -> Bin.
