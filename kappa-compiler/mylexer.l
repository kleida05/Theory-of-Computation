%{
   #include <stdio.h>
   #include <stdlib.h>
   #include <string.h>
   #include "cgen.h"
   #include "myanalyzer.tab.h"

   int line_num = 1;
   char *line_text = "";      /* text of the current line, used in error messages */

   static int first_call = 1;

   static void save_line(const char *text) {
     line_text = strdup(text);
     line_text[strcspn(line_text, "\r")] = '\0';
   }

   /* The token list goes to stderr, so that stdout holds only the C program:
      ./mycompiler < test.ka > test.c                                         */
   #define TOKEN(name, code) \
     { fprintf(stderr, "Token %s: %s\n", name, yytext); yylval.str = strdup(yytext); return code; }
%}

%option noinput nounput

/* Used once, to save the text of line 1 before it is analyzed */
%x FIRST_LINE

DIGIT       [0-9]
ID          [a-zA-Z][0-9a-zA-Z_]*
NUMBER      0|[1-9]{DIGIT}*
REAL        ({NUMBER})"."{DIGIT}+([eE][+-]?({NUMBER}))?
CHAR        [-a-zA-Z0-9., +*/:_$%!#@&~^()]
ESCAPE      \\[ntr\\"]
STRING      \"({CHAR}|{ESCAPE})*\"

%%

%{
   if (first_call) { first_call = 0; BEGIN(FIRST_LINE); }
%}

<FIRST_LINE>.+  { save_line(yytext); yyless(0); BEGIN(INITIAL); }
<FIRST_LINE>\n  { yyless(0); BEGIN(INITIAL); }

integer     TOKEN("KEYWORD_INTEGER", KW_INTEGER)
scalar      TOKEN("KEYWORD_SCALAR", KW_SCALAR)
str         TOKEN("KEYWORD_STR", KW_STR)
boolean     TOKEN("KEYWORD_BOOLEAN", KW_BOOLEAN)
True        TOKEN("KEYWORD_TRUE", KW_TRUE)
False       TOKEN("KEYWORD_FALSE", KW_FALSE)
const       TOKEN("KEYWORD_CONST", KW_CONST)
if          TOKEN("KEYWORD_IF", KW_IF)
else        TOKEN("KEYWORD_ELSE", KW_ELSE)
endif       TOKEN("KEYWORD_ENDIF", KW_ENDIF)
for         TOKEN("KEYWORD_FOR", KW_FOR)
in          TOKEN("KEYWORD_IN", KW_IN)
endfor      TOKEN("KEYWORD_ENDFOR", KW_ENDFOR)
while       TOKEN("KEYWORD_WHILE", KW_WHILE)
endwhile    TOKEN("KEYWORD_ENDWHILE", KW_ENDWHILE)
break       TOKEN("KEYWORD_BREAK", KW_BREAK)
continue    TOKEN("KEYWORD_CONTINUE", KW_CONTINUE)
not         TOKEN("KEYWORD_NOT", KW_NOT)
and         TOKEN("KEYWORD_AND", KW_AND)
or          TOKEN("KEYWORD_OR", KW_OR)
def         TOKEN("KEYWORD_DEF", KW_DEF)
enddef      TOKEN("KEYWORD_ENDDEF", KW_ENDDEF)
main        TOKEN("KEYWORD_BEGIN", KW_MAIN)
return      TOKEN("KEYWORD_RETURN", KW_RETURN)
comp        TOKEN("KEYWORD_COMP", KW_COMP)
endcomp     TOKEN("KEYWORD_ENDCOMP", KW_ENDCOMP)
of          TOKEN("KEYWORD_OF", KW_OF)

{ID}        TOKEN("IDENTIFIER", TK_ID)
{NUMBER}    TOKEN("CONST_INT", TK_INT)
{REAL}      TOKEN("CONST_REAL", TK_REAL)
{STRING}    TOKEN("CONST_STRING", TK_STRING)

"**"        TOKEN("POWER_OP", TK_POWER)
"=="        TOKEN("EQUAL_OP", TK_EQUAL)
"!="        TOKEN("NOT_EQUAL_OP", TK_NOT_EQUAL)
"<="        TOKEN("LESS_EQUAL_OP", TK_LESS_EQUAL)
">="        TOKEN("GREATER_EQUAL_OP", TK_GREATER_EQUAL)
"+="        TOKEN("PLUS_ASSIGN_OP", TK_PLUS_ASSIGN)
"-="        TOKEN("MINUS_ASSIGN_OP", TK_MINUS_ASSIGN)
"*="        TOKEN("MULTIPLY_ASSIGN_OP", TK_MULTIPLY_ASSIGN)
"/="        TOKEN("DIVIDE_ASSIGN_OP", TK_DIVIDE_ASSIGN)
"%="        TOKEN("MODULO_ASSIGN_OP", TK_MODULE_ASSIGN)
":="        TOKEN("COLON_ASSIGN_OP", TK_COLON_ASSIGN)
"->"        TOKEN("ARROW", TK_ARROW)

"+"         TOKEN("PLUS_OP", '+')
"-"         TOKEN("MINUS_OP", '-')
"*"         TOKEN("MULTIPLY_OP", '*')
"/"         TOKEN("DIVIDE_OP", '/')
"%"         TOKEN("MODULO_OP", '%')
"<"         TOKEN("LESS_OP", '<')
">"         TOKEN("GREATER_OP", '>')
"="         TOKEN("ASSIGN_OP", '=')

";"         TOKEN("SEMICOLON", ';')
"("         TOKEN("LEFT_PARENTHESIS", '(')
")"         TOKEN("RIGHT_PARENTHESIS", ')')
","         TOKEN("COMMA", ',')
"["         TOKEN("LEFT_BRACKET", '[')
"]"         TOKEN("RIGHT_BRACKET", ']')
":"         TOKEN("COLON", ':')
"."         TOKEN("DOT", '.')
"#"         TOKEN("HASH", '#')

"--"[^\n]*  /* skip comments */
[ \r\t]+    /* skip whitespace */

\n.*        { /* new line: keep its text, then analyze it normally */
              ++line_num; save_line(yytext + 1); yyless(1); }

<<EOF>>     return 0;

[\x80-\xff]+|.  { fprintf(stderr, "Unrecognized token %s in line %d: %s\n", yytext, line_num, line_text);
                  exit(1); }

%%
