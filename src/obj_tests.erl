%%% @author Tony Rogvall <tony@rogvall.se>
%%% @copyright (C) 2026, Tony Rogvall
%%% @doc
%%%    eunit:test(obj_tests, [verbose])
%%%    The files in priv/test are obj.c, compiled for different machines, but
%%%    for *.macho. The numbers are from readelf and llvm-objdump.
%%% @end

-module(obj_tests).

-include_lib("eunit/include/eunit.hrl").

file(Name) ->
    Dir = filename:dirname(filename:dirname(code:which(?MODULE))),
    filename:join([Dir,"priv","test",Name]).

load(Name) -> load(Name, #{}).
load(Name, Options) -> {ok,Obj} = obj:load(file(Name), Options), Obj.

header_test_() ->
    [{Name, ?_assertEqual(Want, begin
				    O = load(Name),
				    {obj:format(O),obj:machine(O),obj:endian(O),
				     obj:type(O),obj:entry(O)}
				end)} ||
	{Name,Want} <-
	    [{"x86_64.elf", {elf,x86_64,little,program,16#401022}},
	     {"x86_32.elf", {elf,x86_32,little,program,16#804901f}},
	     {"arm64.elf", {elf,arm64,little,program,16#210184}},
	     {"x86_64s.so", {elf,x86_64,little,shared,16#1072}},
	     {"riscv32.o", {elf,riscv32,little,object,undefined}},
	     {"ppc64be.o", {elf,ppc64,big,object,undefined}},
	     {"macho_x86_64.o", {macho,x86_64,little,object,undefined}},
	     {"macho_arm64.o", {macho,arm64,little,object,undefined}},
	     {"fat.macho", {macho,x86_32,little,program,16#1de0}},
	     {"fib.x86.macho", {macho,x86_32,little,program,16#1f14}},
	     {"t.hex", {ihex,undefined,undefined,undefined,16#804901f}},
	     {"t.s19", {s19,undefined,undefined,undefined,16#804901f}}]].

%% the zeros after the data are there too
segments_test() ->
    O = load("x86_64.elf"),
    ?assertMatch([{16#400000,_},{16#401000,_},{16#402000,_},{16#403000,_}],
		 obj:segments(O)),
    {_,Data} = lists:last(obj:segments(O)),
    ?assertEqual(16#1b0, byte_size(Data)),
    {ok,#{addr := A}} = obj:symbol(O, "data"),
    ?assertMatch(<<1:32/little,2:32/little,3:32/little,4:32/little,_/binary>>,
		 binary:part(Data, A - 16#403000, 16)),
    ?assertEqual([], obj:segments(load("riscv32.o"))).

%% the same program, so the same bytes at the same addresses
hex_test() ->
    Segments = obj:segments(load("t.hex")),
    ?assertEqual(Segments, obj:segments(load("t.s19"))),
    Elf = obj:segments(load("x86_32.elf")),
    [?assert(lists:any(fun({A1,B1}) ->
			       A >= A1 andalso
				   A + byte_size(B) =< A1 + byte_size(B1) andalso
				   binary:part(B1, A-A1, byte_size(B)) =:= B
		       end, Elf)) || {A,B} <- Segments].

symbols_test() ->
    ?assertMatch({ok,#{addr := 16#40100a, size := 24, type := function,
		       bind := global, section := ".text"}},
		 obj:symbol(load("x86_64.elf"), "add")),
    ?assertMatch({ok,#{bind := weak}}, obj:symbol(load("x86_64.elf"), "weakf")),
    %% stripped, but has dynamic symbols
    ?assertMatch({ok,#{type := function}}, obj:symbol(load("x86_64s.so"), "add")),
    ?assertMatch({ok,#{type := function, bind := global, section := "__TEXT,__text"}},
		 obj:symbol(load("macho_arm64.o"), "_add")),
    ?assertEqual(false, obj:symbol(load("arm64.elf"), "nothing")).

section_test() ->
    O = load("arm64.elf"),
    [#{addr := A, size := Size, flags := Flags}] =
	[S || #{name := ".text"} = S <- obj:sections(O)],
    ?assertEqual([alloc,execute], Flags),
    {ok,Code} = obj:section(O, ".text"),
    ?assertEqual(Size, byte_size(Code)),
    ?assertEqual([Code], [binary:part(B, A-A1, Size) ||
			     {A1,B} <- obj:segments(O), A >= A1,
			     A < A1 + byte_size(B)]),
    ?assertEqual({ok,<<>>}, obj:section(O, ".bss")),
    ?assertEqual(false, obj:section(O, ".nothing")).

fat_test() ->
    O = load("fat.macho", #{machine => x86_64}),
    ?assertEqual({x86_64,16#100000da0}, {obj:machine(O),obj:entry(O)}),
    ?assertMatch([{16#100000000,<<16#feedfacf:32/little,_/binary>>}|_],
		 obj:segments(O)),
    ?assertEqual({error,cpu_not_found},
		 obj:load(file("fat.macho"), #{machine => arm64})).

bin_test() ->
    O = load("t.hex", #{format => bin, addr => 16#1000, machine => x86_32}),
    {ok,Bin} = file:read_file(file("t.hex")),
    ?assertEqual([{16#1000,Bin}], obj:segments(O)),
    ?assertEqual({x86_32,16#1000}, {obj:machine(O),obj:entry(O)}).

errors_test() ->
    ?assertEqual({error,enoent}, obj:load(file("nothing"))),
    ?assertMatch({error,{unknown_format,_}}, obj:load(file("obj.c"))),
    {ok,Bin} = file:read_file(file("x86_64.elf")),
    ?assertMatch({error,{bad_file,elf,_}},
		 obj:load_binary(binary:part(Bin, 0, 100), #{})),
    {ok,Hex} = file:read_file(file("t.hex")),
    ?assertMatch({error,{bad_file,ihex,checksum_error}},
		 obj:load_binary(binary:replace(Hex, <<"04EE">>, <<"04EF">>), #{})).
