%%% File    : obj_s19.erl
%%% Author  : Tony Rogvall <tony@rogvall.se>
%%% Description : Read/Write? s19 format
%%% Created : 14 Apr 2009 by Tony Rogvall <tony@rogvall.se>

-module(obj_s19).

-export([load/1, load_binary/1]).

load(File) ->
    case file:read_file(File) of
	{ok,Bin} ->
	    {_Start,Lines} = decode(Bin),
	    {ok,merge(Lines)};
	Error ->
	    Error
    end.

%% also with the start address, 0 when there is none
load_binary(Bin) ->
    {Start,Lines} = decode(Bin),
    {ok,Start,merge(Lines)}.

merge(Lines) ->
    case lists:keysort(1, Lines) of
	[{Addr0,Data}|Rest] ->
	    merge(Addr0,Data,Rest,[]);
	[] ->
	    []
    end.

merge(Addr,Data,[{Addr1,Data1}|Rest],Acc) when Addr1 == Addr+size(Data) ->
    merge(Addr,<<Data/binary,Data1/binary>>,Rest,Acc);
merge(Addr,Data,[{Addr1,Data1}|Rest],Acc) ->
    merge(Addr1,Data1,Rest,[{Addr,Data}|Acc]);
merge(Addr,Data,[],Acc) ->
    lists:reverse([{Addr,Data}|Acc]).


decode(Bin) ->
    decode(Bin, []).


decode(<<$\s,Bin/binary>>, Lns) ->  decode(Bin, Lns);
decode(<<$\t,Bin/binary>>, Lns) ->  decode(Bin, Lns);
decode(<<$\n,Bin/binary>>, Lns) ->  decode(Bin, Lns);
decode(<<$\r,Bin/binary>>, Lns) ->  decode(Bin, Lns);
decode(<<$S,Code,X1,X2,Bin/binary>>, Lns) ->
    Len = byte(X1,X2),
    {Line,Bin2} = split_binary(Bin,Len*2),
    decode_line(Code,Line,Bin2,Lns,Len);
decode(<<>>, Lns) ->
    {0,lists:reverse(Lns)}.

decode_line($0,<<A1,A2,A3,A4,Line/binary>>, Bin, Lns, Cs) ->
    %% header, a text
    _Data = decode_data(Line,<<>>, Cs+byte(A1,A2)+byte(A3,A4)),
    decode(Bin, Lns);
decode_line($1,<<A1,A2,A3,A4,Line/binary>>, Bin, Lns, Cs) ->
    A12 = byte(A1,A2),
    A34 = byte(A3,A4),
    Addr = (A12 bsl 8)+A34,
    Data = decode_data(Line,<<>>, Cs+A12+A34),
    decode(Bin, [{Addr,Data}|Lns]);
decode_line($2,<<A1,A2,A3,A4,A5,A6,Line/binary>>, Bin, Lns,Cs) ->
    A12 = byte(A1,A2),
    A34 = byte(A3,A4),
    A56 = byte(A5,A6),
    Addr = (A12 bsl 16)+(A34 bsl 8)+A56,
    Data = decode_data(Line,<<>>, Cs+A12+A34+A56),
    decode(Bin, [{Addr,Data}|Lns]);
decode_line($3,<<A1,A2,A3,A4,A5,A6,A7,A8,Line/binary>>, Bin, Lns,Cs) ->
    A12 = byte(A1,A2),
    A34 = byte(A3,A4),
    A56 = byte(A5,A6),
    A78 = byte(A7,A8),
    Addr = (A12 bsl 24)+(A34 bsl 16)+(A56 bsl 8)+A78,
    Data = decode_data(Line,<<>>, Cs+A12+A34+A56+A78),
    decode(Bin, [{Addr,Data}|Lns]);
decode_line($5,<<A1,A2,A3,A4,Line/binary>>, Bin, Lns, Cs) ->
    A12 = byte(A1,A2), %% Record count
    A34 = byte(A3,A4),
    _Data = decode_data(Line,<<>>, Cs+A12+A34),
    decode(Bin, Lns);
decode_line($7, Line, _Bin, Lns, Cs) ->
    {start(Line, Cs),lists:reverse(Lns)};
decode_line($8, Line, _Bin, Lns, Cs) ->
    {start(Line, Cs),lists:reverse(Lns)};
decode_line($9, Line, _Bin, Lns, Cs) ->
    {start(Line, Cs),lists:reverse(Lns)}.

%% the address in the last line, before the checksum
start(Line, Cs) ->
    binary:decode_unsigned(decode_data(Line, <<>>, Cs)).

decode_data(<<X1,X2>>, Bin, Cs) ->
    CheckSum = byte(X1,X2),
    if CheckSum == (bnot Cs) band 16#ff ->
	    Bin;
       true ->
	    erlang:error(checksum_error)
    end;
decode_data(<<X1,X2,Data/binary>>, Bin, Cs) ->
    Byte = byte(X1,X2),
    decode_data(Data, <<Bin/binary,Byte>>, Cs+Byte).



byte(X1,X2) ->
    H0 = X1-$0,
    H1 = if H0 > 9 -> (H0 band 16#1f) - 7; true -> H0 end,
    L0 = X2-$0,
    L1 = if L0 > 9 -> (L0 band 16#1f) - 7; true -> L0 end,
    (H1 bsl 4)+L1.

    
		 

	    
    

    



    


