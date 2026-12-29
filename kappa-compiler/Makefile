mycompiler: mylexer.l myanalyzer.y cgen.c cgen.h
	bison -d -v -r all myanalyzer.y
	flex mylexer.l
	gcc -o mycompiler lex.yy.c myanalyzer.tab.c cgen.c -lfl

# make correct1.c : translates correct1.ka to C
%.c: %.ka mycompiler
	./mycompiler < $< > $@

# make correct1 : compiles correct1.c
correct1 correct2: %: %.c kappalib.h
	gcc -std=c99 -Wall -o $@ $< -lm

clean:
	rm -f mycompiler lex.yy.c myanalyzer.tab.c myanalyzer.tab.h myanalyzer.output correct1 correct2

.PHONY: clean
