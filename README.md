# obj

Object files, the same way for all formats.

| Format | Module | |
|--------|--------|--|
| ELF | `obj_elf` | 32 and 64 bits, both byte orders |
| Mach-O | `obj_macho` | 32 and 64 bits, and files for many machines |
| Intel hex | `obj_ihex` | |
| Motorola S-records | `obj_s19` | |
| bytes | | `format => bin` must be given |

```erlang
{ok,Obj} = obj:load("prog.elf"),
obj:format(Obj).           %% elf, macho, ihex, s19, bin
obj:machine(Obj).          %% x86_64, arm64, riscv32 .. undefined for ihex, s19
obj:type(Obj).             %% program, shared, object
obj:entry(Obj).            %% 0 in ihex and s19 when there is no address
obj:segments(Obj).         %% [{Addr,Binary}]
obj:sections(Obj).         %% [#{name, addr, size, flags}]
obj:section(Obj, ".text"). %% {ok,Binary}
obj:symbols(Obj).          %% [#{name, addr, size, type, bind, section}]
obj:symbol(Obj, "main").   %% {ok,#{addr := ..}}

obj:load("rom.bin", #{ format => bin, addr => 16#E000, machine => m6502 }).
obj:load("fat", #{ machine => arm64 }).
```

The machines have the same names as in isa, and the segments are what its
simulators take:

```erlang
S = x86_64_sim:new(#{ load => obj:segments(Obj), regs => #{ pc => obj:entry(Obj) } }).
```

A file that is to be linked has no segments, only sections. Relocation, COFF
and `.a` are not here yet.

    eunit:test(obj_tests).
