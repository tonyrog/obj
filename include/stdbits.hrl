-ifndef(SYSBITS_HRL).
-define(SYSBITS_HRL, true).

-define(uint8(X,E),  X:8/E-unsigned-integer).
-define(uint16(X,E), X:16/E-unsigned-integer).
-define(uint32(X,E), X:32/E-unsigned-integer).
-define(uint64(X,E), X:64/E-unsigned-integer).

-define(int8(X,E),  X:8/E-signed-integer).
-define(int16(X,E), X:16/E-signed-integer).
-define(int32(X,E), X:32/E-signed-integer).
-define(int64(X,E), X:64/E-signed-integer).

-define(float32(X,E), X:32/E-float).
-define(float64(X,E), X:64/E-float).

-endif.
