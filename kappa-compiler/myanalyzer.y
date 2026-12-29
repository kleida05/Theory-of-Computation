%{
	#include <ctype.h>
	#include <stdlib.h>
	#include <stdio.h>
	#include <string.h>
	#include "cgen.h"

	extern int yylex(void);
	extern int line_num;
	extern char *line_text;

	/* The parser reports errors in the format of the assignment,
	   so cgen.c stays exactly as it was given. */
	static void syntax_error(const char *msg);
	#define yyerror syntax_error

	/* What is being translated right now */
	static char *current_comp = NULL;   /* name of the comp, NULL outside of one */
	static char *comp_init = "";        /* its members with an initial value: ".f = f, ..." */
	static char *comp_methods = "";     /* its methods, as pointers to functions */
	static char *prototypes = "";       /* of all functions, so they can be called in any order */
	static int in_function = 0;         /* 1 inside the body of a function */
	static int in_main = 0;             /* 1 inside the body of main */

	static char *indent(const char *code);
	static char *declare(const char *type, const char *list);
	static char *declare_consts(const char *type, const char *list);
	static char *array_declarator(const char *name, const char *size);
	static char *subscript(const char *index);
	static char *function_call(const char *name, const char *args);
	static char *method_call(const char *object, const char *name, const char *args);
	static char *sign(char op, const char *operand);
	static char *for_loop(char *var, char *start, char *stop, char *step, char *body);
	static char *replace_id(const char *code, const char *id, const char *with);
	static char *add_function(char *name, char *args, char *type, char *body);
	static char *add_comp(char *name, char *members, char *functions);
%}

%define parse.error verbose

%union {
	char* str;
}

%token <str> TK_ID      "identifier"
%token <str> TK_INT     "integer constant"
%token <str> TK_REAL    "real constant"
%token <str> TK_STRING  "string"

%token KW_INTEGER "integer"   KW_SCALAR "scalar"      KW_STR "str"        KW_BOOLEAN "boolean"
%token KW_TRUE "True"         KW_FALSE "False"        KW_CONST "const"    KW_IF "if"
%token KW_ELSE "else"         KW_ENDIF "endif"        KW_FOR "for"        KW_IN "in"
%token KW_ENDFOR "endfor"     KW_WHILE "while"        KW_ENDWHILE "endwhile"
%token KW_BREAK "break"       KW_CONTINUE "continue"  KW_NOT "not"        KW_AND "and"
%token KW_OR "or"             KW_DEF "def"            KW_ENDDEF "enddef"  KW_MAIN "main"
%token KW_RETURN "return"     KW_COMP "comp"          KW_ENDCOMP "endcomp"  KW_OF "of"

%token TK_GREATER_EQUAL ">="   TK_LESS_EQUAL "<="   TK_EQUAL "=="   TK_NOT_EQUAL "!="
%token TK_PLUS_ASSIGN "+="     TK_MINUS_ASSIGN "-=" TK_MULTIPLY_ASSIGN "*="
%token TK_DIVIDE_ASSIGN "/="   TK_MODULE_ASSIGN "%=" TK_COLON_ASSIGN ":="
%token TK_POWER "**"           TK_ARROW "->"

/* Priorities from lowest to highest (table of section 2.2.vii) */
%left KW_OR
%left KW_AND
%precedence KW_NOT
%left TK_EQUAL TK_NOT_EQUAL
%left '<' '>' TK_LESS_EQUAL TK_GREATER_EQUAL
%left '+' '-'
%left '*' '/' '%'
%precedence SIGN
%right TK_POWER

%type <str> main_function
%type <str> comp_declarations comp_declaration comp_variables_declarations comp_variable_declaration
%type <str> comp_variables_list comp_variable
%type <str> const_declarations const_declaration const_list
%type <str> variables_declarations variable_declaration variables_list declared_variable
%type <str> function_declarations function_declaration function_arguments arguments_list argument
%type <str> return_type data_type function_block main_block local_declarations local_declaration
%type <str> block statements statement assignment if_else_statement while_loop_statement for_loop_statement
%type <str> array_declaration array_size
%type <str> variable expression call function_input expressions_list

%start input

%%

input:
	comp_declarations const_declarations variables_declarations function_declarations main_function
	{
		if (yyerror_count == 0) {
			puts(c_prologue);
			printf("%s%s%s%s%s%s%s", $1, $2, $3, prototypes, *prototypes ? "\n" : "", $4, $5);
			printf("\n/* Your program is syntactically correct! */\n");
		}
	}
;


/* ---------- main ---------- */

main_function:
	KW_DEF KW_MAIN '(' ')' ':' { in_function = in_main = 1; } main_block KW_ENDDEF ';'
		{ in_function = in_main = 0; $$ = template("int main() {\n%s}\n", indent($7)); }
;

main_block:
	%empty                                      { $$ = ""; }
|	local_declarations                          { $$ = $1; }
|	function_block                              { $$ = $1; }
;


/* ---------- comp ---------- */

comp_declarations:
	%empty                                      { $$ = ""; }
|	comp_declarations comp_declaration          { $$ = template("%s%s\n", $1, $2); }
;

comp_declaration:
	KW_COMP TK_ID ':' { current_comp = $2; comp_init = ""; comp_methods = ""; }
	comp_variables_declarations function_declarations KW_ENDCOMP ';'
		{ $$ = add_comp($2, $5, $6); current_comp = NULL; }
;

comp_variables_declarations:
	%empty                                                    { $$ = ""; }
|	comp_variables_declarations comp_variable_declaration     { $$ = template("%s%s\n", $1, $2); }
;

comp_variable_declaration:
	comp_variables_list ':' data_type ';'       { $$ = declare($3, $1); }
;

comp_variables_list:
	comp_variable                               { $$ = $1; }
|	comp_variables_list ',' comp_variable       { $$ = template("%s\n%s", $1, $3); }
;

comp_variable:
	'#' TK_ID                                   { $$ = $2; }
|	'#' TK_ID '[' TK_INT ']'                    { $$ = array_declarator($2, $4); if (!$$) YYABORT; }
;


/* ---------- constants and variables ---------- */

const_declarations:
	%empty                                      { $$ = ""; }
|	const_declarations const_declaration        { $$ = template("%s%s\n", $1, $2); }
;

const_declaration:
	KW_CONST const_list ':' data_type ';'       { $$ = declare_consts($4, $2); }
;

const_list:
	TK_ID '=' expression                        { $$ = template("%s = %s", $1, $3); }
|	const_list ',' TK_ID '=' expression         { $$ = template("%s\n%s = %s", $1, $3, $5); }
;

variables_declarations:
	%empty                                      { $$ = ""; }
|	variables_declarations variable_declaration { $$ = template("%s%s\n", $1, $2); }
;

variable_declaration:
	variables_list ':' data_type ';'            { $$ = declare($3, $1); }
;

variables_list:
	declared_variable                           { $$ = $1; }
|	variables_list ',' declared_variable        { $$ = template("%s\n%s", $1, $3); }
;

/* The size is written as an expression, because "a[3]: integer;" and "a[3] = 1;"
   look the same up to ']'. array_declarator() accepts only a positive constant. */
declared_variable:
	TK_ID                                       { $$ = $1; }
|	TK_ID '[' expression ']'                    { $$ = array_declarator($1, $3); if (!$$) YYABORT; }
;

data_type:
	KW_INTEGER                                  { $$ = "int"; }
|	KW_SCALAR                                   { $$ = "double"; }
|	KW_STR                                      { $$ = "char*"; }
|	KW_BOOLEAN                                  { $$ = "int"; }
|	TK_ID                                       { $$ = $1; }
;


/* ---------- functions ---------- */

function_declarations:
	%empty                                      { $$ = ""; }
|	function_declarations function_declaration  { $$ = template("%s%s\n", $1, $2); }
;

function_declaration:
	KW_DEF TK_ID '(' function_arguments ')' return_type ':' { in_function = 1; } function_block KW_ENDDEF ';'
		{ in_function = 0; $$ = add_function($2, $4, $6, $9); }
;

function_arguments:
	%empty                                      { $$ = ""; }
|	arguments_list                              { $$ = $1; }
;

arguments_list:
	argument                                    { $$ = $1; }
|	arguments_list ',' argument                 { $$ = template("%s, %s", $1, $3); }
;

argument:
	TK_ID ':' data_type                         { $$ = template("%s %s", $3, $1); }
|	TK_ID '[' ']' ':' data_type                 { $$ = template("%s *%s", $5, $1); }
|	TK_ID '[' TK_INT ']' ':' data_type          { $$ = array_declarator($1, $3); if (!$$) YYABORT;
	                                              $$ = template("%s %s", $6, $$); }
;

return_type:
	%empty                                      { $$ = "void"; }
|	TK_ARROW data_type                          { $$ = $2; }
;

/* Optional local declarations, then at least one statement */
function_block:
	statements                                  { $$ = $1; }
|	local_declarations statements               { $$ = template("%s%s", $1, $2); }
;

local_declarations:
	local_declaration                           { $$ = template("%s\n", $1); }
|	local_declarations local_declaration        { $$ = template("%s%s\n", $1, $2); }
;

local_declaration:
	variable_declaration                        { $$ = $1; }
|	const_declaration                           { $$ = $1; }
;


/* ---------- statements ---------- */

statements:
	statement                                   { $$ = template("%s\n", $1); }
|	statements statement                        { $$ = template("%s%s\n", $1, $2); }
;

statement:
	assignment ';'                              { $$ = template("%s;", $1); }
|	call ';'                                    { $$ = template("%s;", $1); }
|	array_declaration ';'                       { $$ = $1; }
|	if_else_statement ';'                       { $$ = $1; }
|	while_loop_statement ';'                    { $$ = $1; }
|	for_loop_statement ';'                      { $$ = $1; }
|	KW_BREAK ';'                                { $$ = "break;"; }
|	KW_CONTINUE ';'                             { $$ = "continue;"; }
|	KW_RETURN ';'                               { $$ = in_main ? "return 0;" : "return;"; }
|	KW_RETURN expression ';'                    { $$ = template("return %s;", $2); }
|	';'                                         { $$ = ";"; }
;

assignment:
	variable '=' expression                     { $$ = template("%s = %s", $1, $3); }
|	variable TK_PLUS_ASSIGN expression          { $$ = template("%s += %s", $1, $3); }
|	variable TK_MINUS_ASSIGN expression         { $$ = template("%s -= %s", $1, $3); }
|	variable TK_MULTIPLY_ASSIGN expression      { $$ = template("%s *= %s", $1, $3); }
|	variable TK_DIVIDE_ASSIGN expression        { $$ = template("%s /= %s", $1, $3); }
|	variable TK_MODULE_ASSIGN expression        { $$ = template("%s = (int)(%s) %% (int)(%s)", $1, $1, $3); }
;

if_else_statement:
	KW_IF '(' expression ')' ':' block KW_ENDIF
		{ $$ = template("if (%s) {\n%s}", $3, indent($6)); }
|	KW_IF '(' expression ')' ':' block KW_ELSE ':' block KW_ENDIF
		{ $$ = template("if (%s) {\n%s} else {\n%s}", $3, indent($6), indent($9)); }
;

while_loop_statement:
	KW_WHILE '(' expression ')' ':' block KW_ENDWHILE
		{ $$ = template("while (%s) {\n%s}", $3, indent($6)); }
;

for_loop_statement:
	KW_FOR TK_ID KW_IN '[' expression ':' expression ']' ':' block KW_ENDFOR
		{ $$ = for_loop($2, $5, $7, NULL, $10); }
|	KW_FOR TK_ID KW_IN '[' expression ':' expression ':' expression ']' ':' block KW_ENDFOR
		{ $$ = for_loop($2, $5, $7, $9, $12); }
;

/* Zero or more statements */
block:
	%empty                                      { $$ = ""; }
|	statements                                  { $$ = $1; }
;

/* new := [expr for elm:size]:type    and    new := [expr for elm:type in array of size]:type */
array_declaration:
	TK_ID TK_COLON_ASSIGN '[' expression KW_FOR TK_ID ':' array_size ']' ':' data_type
		{
			$$ = template("%s* %s = (%s*)malloc(%s * sizeof(%s));\n"
			              "for (int %s = 0; %s < %s; ++%s) {\n    %s[%s] = %s;\n}",
			              $11, $1, $11, $8, $11, $6, $6, $8, $6, $1, $6, $4);
		}
|	TK_ID TK_COLON_ASSIGN '[' expression KW_FOR TK_ID ':' data_type KW_IN TK_ID KW_OF array_size ']' ':' data_type
		{
			char *i = template("%s_i", $10);
			char *elm = template("%s[%s]", $10, i);
			$$ = template("%s* %s = (%s*)malloc(%s * sizeof(%s));\n"
			              "for (int %s = 0; %s < %s; ++%s) {\n    %s[%s] = %s;\n}",
			              $15, $1, $15, $12, $15, i, i, $12, i, $1, i, replace_id($4, $6, elm));
		}
;

array_size:
	TK_INT                                      { $$ = $1; }
|	TK_ID                                       { $$ = $1; }
;


/* ---------- expressions ---------- */

variable:
	TK_ID                                       { $$ = $1; }
|	TK_ID '[' expression ']'                    { $$ = template("%s[%s]", $1, subscript($3)); }
|	'#' TK_ID
		{
			if (!current_comp) { yyerror("syntax error, '#' member used outside of a comp"); YYABORT; }
			$$ = template("self->%s", $2);
		}
|	'#' TK_ID '[' expression ']'
		{
			if (!current_comp) { yyerror("syntax error, '#' member used outside of a comp"); YYABORT; }
			$$ = template("self->%s[%s]", $2, subscript($4));
		}
|	variable '.' '#' TK_ID                      { $$ = template("%s.%s", $1, $4); }
|	variable '.' '#' TK_ID '[' expression ']'   { $$ = template("%s.%s[%s]", $1, $4, subscript($6)); }
|	variable '.' TK_ID                          { $$ = template("%s.%s", $1, $3); }
|	variable '.' TK_ID '[' expression ']'       { $$ = template("%s.%s[%s]", $1, $3, subscript($5)); }
;

call:
	TK_ID '(' function_input ')'                { $$ = function_call($1, $3); }
|	variable '.' TK_ID '(' function_input ')'   { $$ = method_call($1, $3, $5); }
;

function_input:
	%empty                                      { $$ = ""; }
|	expressions_list                            { $$ = $1; }
;

expressions_list:
	expression                                  { $$ = $1; }
|	expressions_list ',' expression             { $$ = template("%s, %s", $1, $3); }
;

expression:
	variable                                    { $$ = $1; }
|	call                                        { $$ = $1; }
|	TK_INT                                      { $$ = $1; }
|	TK_REAL                                     { $$ = $1; }
|	TK_STRING                                   { $$ = $1; }
|	KW_TRUE                                     { $$ = "1"; }
|	KW_FALSE                                    { $$ = "0"; }
|	'(' expression ')'                          { $$ = template("(%s)", $2); }
|	expression TK_POWER expression              { $$ = template("pow(%s, %s)", $1, $3); }
|	'+' expression  %prec SIGN                  { $$ = sign('+', $2); }
|	'-' expression  %prec SIGN                  { $$ = sign('-', $2); }
|	expression '*' expression                   { $$ = template("%s * %s", $1, $3); }
|	expression '/' expression                   { $$ = template("%s / %s", $1, $3); }
|	expression '%' expression                   { $$ = template("((int)(%s) %% (int)(%s))", $1, $3); }
|	expression '+' expression                   { $$ = template("%s + %s", $1, $3); }
|	expression '-' expression                   { $$ = template("%s - %s", $1, $3); }
|	expression '<' expression                   { $$ = template("%s < %s", $1, $3); }
|	expression '>' expression                   { $$ = template("%s > %s", $1, $3); }
|	expression TK_LESS_EQUAL expression         { $$ = template("%s <= %s", $1, $3); }
|	expression TK_GREATER_EQUAL expression      { $$ = template("%s >= %s", $1, $3); }
|	expression TK_EQUAL expression              { $$ = template("%s == %s", $1, $3); }
|	expression TK_NOT_EQUAL expression          { $$ = template("%s != %s", $1, $3); }
|	KW_NOT expression                           { $$ = template("!(%s)", $2); }
|	expression KW_AND expression                { $$ = template("%s && %s", $1, $3); }
|	expression KW_OR expression                 { $$ = template("%s || %s", $1, $3); }
;

%%

/* Syntax error in line 6: enddef; (unexpected enddef, expecting ')') */
static void syntax_error(const char *msg) {
	const char *detail = strstr(msg, ", ");
	fprintf(stderr, "Syntax error in line %d: %s", line_num, line_text + strspn(line_text, " \t"));
	if (detail) fprintf(stderr, " (%s)", detail + 2);
	fprintf(stderr, "\n");
	yyerror_count++;
}

/* ---------- table of the comps declared so far ---------- */

#define MAX_COMPS 256
static struct { char *name, *init; } comps[MAX_COMPS];
static int comps_count = 0;

/* The initial value of a comp, e.g. "{ .area = area }". NULL if it is not a comp. */
static char *find_comp(const char *name) {
	for (int i = 0; i < comps_count; i++)
		if (strcmp(comps[i].name, name) == 0) return comps[i].init;
	return NULL;
}

static void add_init(const char *name, const char *value) {
	comp_init = template("%s%s.%s = %s", comp_init, *comp_init ? ", " : "", name, value);
}

/* ---------- code generation ---------- */

/* Adds four spaces at the start of every line */
static char *indent(const char *code) {
	char *out = "";
	while (*code) {
		int len = strcspn(code, "\n");
		out = template("%s    %.*s\n", out, len, code);
		code += len;
		if (*code) code++;
	}
	return out;
}

/* "a[10]", only when the size is a positive integer constant */
static char *array_declarator(const char *name, const char *size) {
	if (strspn(size, "0123456789") != strlen(size) || strcmp(size, "0") == 0) {
		yyerror("syntax error, array size must be a positive integer constant");
		return NULL;
	}
	return template("%s[%s]", name, size);
}

/* Declares variables. The names in the list are separated by newlines.
   Strings need a '*' on every name and comps need their initial value. */
static char *declare(const char *type, const char *list) {
	char *names = strdup(list), *out = "";
	int is_str = strcmp(type, "char*") == 0;
	char *init = find_comp(type);

	for (char *v = strtok(names, "\n"); v; v = strtok(NULL, "\n")) {
		char *item = template("%s%s", is_str ? "*" : "", v);
		if (init) {
			char *bracket = strchr(v, '[');
			/* a global variable cannot be initialized from another variable in C99 */
			char *value = in_function ? template("ctor_%s", type) : init;
			if (bracket) value = template("{ [0 ... %d] = %s }", atoi(bracket + 1) - 1, value);
			if (current_comp && !in_function)   /* member of another comp */
				add_init(template("%.*s", (int)strcspn(v, "["), v), value);
			else
				item = template("%s = %s", v, value);
		}
		out = template("%s%s%s", out, *out ? ", " : "", item);
	}
	return template("%s %s;", is_str ? "char" : type, out);
}

static char *declare_consts(const char *type, const char *list) {
	char *names = strdup(list), *out = "";
	int is_str = strcmp(type, "char*") == 0;
	for (char *v = strtok(names, "\n"); v; v = strtok(NULL, "\n"))
		out = template("%s%s%s%s", out, *out ? ", " : "", is_str ? "*" : "", v);
	return template("const %s %s;", is_str ? "char" : type, out);
}

/* pow() returns double, which is not a valid index in C */
static char *subscript(const char *index) {
	return strstr(index, "pow(") ? template("(int)(%s)", index) : (char *)index;
}

/* writeInteger and writeScalar are printf macros, so the type of the value must match */
static char *function_call(const char *name, const char *args) {
	if (strcmp(name, "writeInteger") == 0 && strstr(args, "pow("))
		return template("%s((int)(%s))", name, args);
	if (strcmp(name, "writeScalar") == 0 && *args)
		return template("%s((double)(%s))", name, args);
	return template("%s(%s)", name, args);
}

/* c.move(1, 2)  ->  c.move(&c, 1, 2) */
static char *method_call(const char *object, const char *name, const char *args) {
	return template("%s.%s(&%s%s%s)", object, name, object, *args ? ", " : "", args);
}

/* - -a must not become --a */
static char *sign(char op, const char *operand) {
	if (*operand == '-' || *operand == '+') return template("%c(%s)", op, operand);
	return template("%c%s", op, operand);
}

/* A constant negative step counts down, so the comparison is reversed */
static char *for_loop(char *var, char *start, char *stop, char *step, char *body) {
	int down = step && step[0] == '-' && strspn(step + 1, "0123456789") == strlen(step + 1);
	char *next = step ? template("%s += %s", var, step) : template("%s++", var);
	return template("for (int %s = %s; %s %s %s; %s) {\n%s}",
	                var, start, var, down ? ">" : "<", stop, next, indent(body));
}

/* Replaces an identifier in C code, except inside strings and after '.' or '->' */
static char *replace_id(const char *code, const char *id, const char *with) {
	char *out = "";
	char prev = ' ';
	while (*code) {
		int len = 1;
		if (*code == '"') {
			while (code[len] != '"') len += code[len] == '\\' ? 2 : 1;
			len++;
		} else if (isalnum((unsigned char)*code) || *code == '_') {
			while (isalnum((unsigned char)code[len]) || code[len] == '_') len++;
			if (len == (int)strlen(id) && strncmp(code, id, len) == 0 && prev != '.' && prev != '>') {
				out = template("%s%s", out, with);
				prev = *code;
				code += len;
				continue;
			}
		}
		out = template("%s%.*s", out, len, code);
		prev = code[len - 1];
		code += len;
	}
	return out;
}

/* A function, or a method when a comp is being declared */
static char *add_function(char *name, char *args, char *type, char *body) {
	if (current_comp) {
		args = template("struct %s *self%s%s", current_comp, *args ? ", " : "", args);
		comp_methods = template("%s%s (*%s)(%s);\n", comp_methods, type, name, args);
		add_init(name, name);
	} else {
		prototypes = template("%s%s %s(%s);\n", prototypes, type, name, args);
	}
	return template("%s %s(%s) {\n%s}\n", type, name, args, indent(body));
}

/* typedef struct, then the methods, then the ctor_ variable (section 2.3.1) */
static char *add_comp(char *name, char *members, char *functions) {
	char *init = *comp_init ? template("{ %s }", comp_init) : "{ 0 }";
	if (comps_count == MAX_COMPS) { fprintf(stderr, "Too many comps\n"); exit(1); }
	comps[comps_count].name = name;
	comps[comps_count++].init = init;
	return template("typedef struct %s {\n%s%s} %s;\n\n%s%s ctor_%s = %s;\n",
	                name, indent(members), indent(comp_methods), name, functions, name, name, init);
}

int main() {
	if (yyparse() != 0) {
		fprintf(stderr, "Rejected!\n");
		return 1;
	}
	return 0;
}
