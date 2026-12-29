# Kappa to C Compiler

A source-to-source compiler that translates programs written in Kappa, a small
teaching language, into C99. It is built with Flex (lexer) and Bison (parser).


## Build and run

Requires `flex`, `bison`, `gcc` and `make`.

```
make
./mycompiler < correct1.ka > correct1.c
gcc -std=c99 -Wall correct1.c -o correct1 -lm
./correct1
```

