%%% @author Tony Rogvall <tony@rogvall.se>
%%% @copyright (C) 2013, Tony Rogvall
%%% @doc
%%%    gfile
%%% @end
%%% Created : 11 Apr 2013 by Tony Rogvall <tony@rogvall.se>

-module(obj_gfile).

-export([open/1, open/2, binary/1, close/1]).
-export([read/3, write/3, offset/2]).
-export([read_int8/3, read_uint8/3]).
-export([read_int16/3, read_uint16/3]).
-export([read_int32/3, read_uint32/3]).
-export([read_int64/3, read_uint64/3]).
-export([read_float32/3]).
-export([read_float64/3]).
-export([read_record/4]).

%% internal
-export([file_close_/3, noop_/1]).

-include("../include/stdbits.hrl").

open(File) ->
    open(File, [read]).

open(File, Opts) ->
    Caller = self(),
    Ref = make_ref(),
    spawn(fun() ->
		  case file:open(File, Opts++[binary]) of
		      {ok,Fd} ->
			  Msg = {Ref,close},
			  Handle = resource:notify_when_destroyed(self(),Msg),
			  Caller ! {Ref,{ok,Fd,Handle}},
			  %% make sure refences to Handle is destroyed in 
			  %% this process, and wait for message
			  erlang:hibernate(?MODULE,file_close_,[Fd,File,Ref]);
		      Error ->
			  Caller ! {Ref,Error}
		  end
	  end),
    receive
	{Ref, {ok,Fd,Handle}} ->
	    {ok,fd_(Fd,Handle)};
	{Ref, Error} ->
	    Error
    end.

fd_(Fd,Handle) ->
    fun
	({read,Offset,Size}) ->
	    file:pread(Fd, Offset, Size);
	({write,Offset,Data}) ->
	    file:pwrite(Fd, Offset, Data);
	(close) ->
	    file:close(Fd),
	    ok;
	(noop) -> %% dummy to keep the Handle in closure
	    ?MODULE:noop_(Handle),
	    ok
    end.

noop_(_Handle) ->  %% make sure handle is kept
    ok.

read(Handle,Offset,Size) when is_integer(Offset), Offset >= 0,
			      is_integer(Size), Size >= 0 ->
    Handle({read,Offset,Size}).

write(Handle,Offset,Data) when is_integer(Offset), Offset >= 0,
			       is_binary(Data) ->
    Handle({write,Offset,Data}).

%% files are closed with garbage collection but close may be used
%% to speed up the process (and free some file resources if needed)
close(Handle) ->
    Handle(close).

%%
%% Create a new Handle with a new offset
%%
offset(Handle,Offset) when is_integer(Offset) ->
    fun({read,Offset0,Size}) ->
	    read(Handle, Offset+Offset0, Size);
       ({write,Offset0,Data}) ->
	    write(Handle, Offset+Offset0, Data);
       (close) ->
	    close(Handle)
    end.

%% must wait here, we can not reference the Handle!!!!
file_close_(Fd,File,Ref) ->
    receive
	{Ref,close} ->
	    erlang:display_string("file:"++to_string(File)++" closed\n"),
	    file:close(Fd)
    end.

to_string(A) when is_atom(A) -> atom_to_list(A);
to_string(B) when is_binary(B) -> binary_to_list(B);
to_string(L) when is_list(L) ->
    try iolist_size(L) of
	_ -> binary_to_list(iolist_to_binary(L))
    catch
	error:_ ->
	    to_string_list(L)
    end.

to_string_elem(A) when is_atom(A) -> atom_to_list(A);
to_string_elem(B) when is_binary(B) -> binary_to_list(B);
to_string_elem(I) when is_integer(I), I >= 0, I =< 255 -> I;
to_string_elem(L) when is_list(L) ->
    try iolist_size(L) of
	_ -> binary_to_list(iolist_to_binary(L))
    catch
	error:_ ->
	    to_string_list(L)
    end.

to_string_list([H|T]) ->
    to_string_elem(H)++to_string_list(T);
to_string_list([]) ->
    [].
    
%%
%% simple binary (read-only) interface, use ram option to open
%% if writable binary is wanted.
%%
binary(Bin) ->
    fun({read,Offset,Size}) ->
	    <<_:Offset/binary,Data:Size/binary,_/binary>> = Bin,
	    {ok,Data};
       ({write,_Offset,_Data}) ->
	    {error, not_supported};
       (close) ->
	    ok;
       (noop) ->
	    ok
    end.


read_int8(Handle, Offset, little) ->
    {ok, <<?int8(X,little)>>} = read(Handle,Offset,1),
    X;
read_int8(Handle, Offset, big) ->
    {ok, <<?int8(X,big)>>} = read(Handle,Offset,1),
    X.

read_uint8(Handle, Offset, little) ->
    {ok, <<?uint8(X,little)>>} = read(Handle,Offset,1),
    X;
read_uint8(Handle, Offset, big) ->
    {ok, <<?uint8(X,big)>>} = read(Handle,Offset,1),
    X.

read_int16(Handle, Offset, little) ->
    {ok, <<?int16(X,little)>>} = read(Handle,Offset,2),
    X;
read_int16(Handle, Offset, big) ->
    {ok, <<?int16(X,big)>>} = read(Handle,Offset,2),
    X.

read_uint16(Handle, Offset, little) ->
    {ok, <<?uint16(X,little)>>} = read(Handle,Offset,2),
    X;
read_uint16(Handle, Offset, big) ->
    {ok, <<?uint16(X,big)>>} = read(Handle,Offset,2),
    X.

read_int32(Handle, Offset, little) ->
    {ok, <<?int32(X,little)>>} = read(Handle,Offset,4),
    X;
read_int32(Handle, Offset, big) ->
    {ok, <<?int32(X,big)>>} = read(Handle,Offset,4),
    X.

read_uint32(Handle, Offset, little) ->
    {ok, <<?uint32(X,little)>>} = read(Handle,Offset,4),
    X;
read_uint32(Handle, Offset, big) ->
    {ok, <<?uint32(X,big)>>} = read(Handle,Offset,4),
    X.

read_int64(Handle, Offset, little) ->
    {ok, <<?int64(X,little)>>} = read(Handle,Offset,8),
    X;
read_int64(Handle, Offset, big) ->
    {ok, <<?int64(X,big)>>} = read(Handle,Offset,8),
    X.

read_uint64(Handle, Offset, little) ->
    {ok, <<?uint64(X,little)>>} = read(Handle,Offset,8),
    X;
read_uint64(Handle, Offset, big) ->
    {ok, <<?uint64(X,big)>>} = read(Handle,Offset,8),
    X.

read_float32(Handle, Offset, little) ->
    {ok, <<?float32(X,little)>>} = read(Handle,Offset,4),
    X;
read_float32(Handle, Offset, big) ->
    {ok, <<?float32(X,big)>>} = read(Handle,Offset,4),
    X.

read_float64(Handle, Offset, little) ->
    {ok, <<?float64(X,little)>>} = read(Handle,Offset,8),
    X;
read_float64(Handle, Offset, big) ->
    {ok, <<?float64(X,big)>>} = read(Handle,Offset,8),
    X.

read_record(Handle, {Record,Xs}, Offset, Endian) when is_atom(Record),
						      is_list(Xs) ->
    Fs = read_record_(Handle, Xs, Offset, Endian, []),
    list_to_tuple([Record|Fs]);
read_record(Handle, Xs, Offset, Endian) when is_list(Xs) ->
    read_record_(Handle, Xs, Offset, Endian, []).
    

read_record_(Handle,[X|Xs],Offset,Endian,Acc) ->
    case X of
	int8 -> 
	    Y = read_int8(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+1,Endian,[Y|Acc]);
	uint8 -> 
	    Y = read_uint8(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+1,Endian,[Y|Acc]);
	int16 -> 
	    Y = read_int16(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+2,Endian,[Y|Acc]);
	uint16 -> 
	    Y = read_uint16(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+2,Endian,[Y|Acc]);
	int32 -> 
	    Y = read_int32(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+4,Endian,[Y|Acc]);
	uint32 -> 
	    Y = read_uint32(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+4,Endian,[Y|Acc]);
	int64 -> 
	    Y = read_int64(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+8,Endian,[Y|Acc]);
	uint64 -> 
	    Y = read_uint64(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+8,Endian,[Y|Acc]);
	float32 -> 
	    Y = read_float32(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+4,Endian,[Y|Acc]);
	float64 -> 
	    Y = read_float64(Handle,Offset,Endian),
	    read_record_(Handle,Xs,Offset+8,Endian,[Y|Acc]);
	{const,Const} ->
	    read_record_(Handle,Xs,Offset,Endian,[Const|Acc]);
	{binary,Size} ->
	    {ok,Y} = read(Handle,Offset,Size),
	    read_record_(Handle,Xs,Offset+Size,Endian,[Y|Acc]);
	{string,Size} ->
	    {ok,Y} = read(Handle,Offset,Size),
	    String = binary_to_list(Y),
	    read_record_(Handle,Xs,Offset+Size,Endian,[String|Acc]);
	{cstring,Size} ->
	    {ok,Y} = read(Handle,Offset,Size),
	    String = lists:takewhile(fun(C) -> C /= 0 end, binary_to_list(Y)),
	    read_record_(Handle,Xs,Offset+Size,Endian,[String|Acc]);
	{skip,N} ->
	    read_record_(Handle,Xs,Offset+N,Endian,Acc)
    end;
read_record_(_Handle, [], _Offset, _Endian, Acc) ->
    lists:reverse(Acc).
