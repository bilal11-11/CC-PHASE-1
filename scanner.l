/* ===================================================================
 * Compiler Construction - Project Phase 1
 * Personalized Lexical Analyzer (Flex)
 *
 * Student : Bilal            Roll No. ends in 015
 * A = 0+1+5 = 6   N = 5 (B,i,l,a,l)   V = 2 (i,a)
 *   A mod 3 = 0 -> identifier: begins with 'B', ends with exactly 2 digits
 *   A mod 4 = 2 -> numbers   : decimal integer + binary (0b...)
 *   V even      -> personalized comment marker is ##
 *   N mod 5 + 1 = 1 -> a string needs >= 1 visible character
 *
 * Build : flex scanner.l && gcc lex.yy.c -o scanner
 * Run   : ./scanner valid_test.txt [output_prefix]
 * =================================================================== */
%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#define MIN_VISIBLE 1            /* N mod 5 + 1 with N = 5 */
#define RAWMAX      8192

static int  line = 1;
static FILE *ftok, *ferr, *fsum;

static int c_kw, c_id, c_num, c_str, c_bc, c_op, c_punc, c_com, c_err;

/* string-literal state */
static char   rawbuf[RAWMAX];
static size_t rawlen;
static int    declen, visible, str_bad, str_line;

static void emit(const char *type, const char *lex, const char *attr) {
    FILE *t[2] = { stdout, ftok };
    for (int i = 0; i < 2; i++) {
        if (attr && *attr) fprintf(t[i], "Line %d: %s -> %s %s\n", line, type, lex, attr);
        else               fprintf(t[i], "Line %d: %s -> %s\n",    line, type, lex);
    }
}

/* quote == 1 : lexeme is wrapped in "..."  (as in the assignment example) */
static void report(int ln, const char *msg, const char *lex, int quote) {
    FILE *t[2] = { stdout, ferr };
    for (int i = 0; i < 2; i++) {
        if (quote) fprintf(t[i], "Line %d: ERROR -> %s \"%s\"\n", ln, msg, lex);
        else       fprintf(t[i], "Line %d: ERROR -> %s %s\n",     ln, msg, lex);
    }
    c_err++;
}

static void raw_add(const char *s) {
    size_t n = strlen(s);
    if (rawlen + n < RAWMAX - 1) { memcpy(rawbuf + rawlen, s, n); rawlen += n; rawbuf[rawlen] = 0; }
}
static void str_begin(void) {
    rawlen = 0; rawbuf[0] = 0; declen = 0; visible = 0; str_bad = 0; str_line = line;
    raw_add("\"");
}
%}

%option noyywrap nounput noinput
%x STR

WORD    [A-Za-z_][A-Za-z0-9_]*
IDENT   B([A-Za-z0-9_]*[A-Za-z_])?[0-9][0-9]
CHARLIT '([^'\\\n]|\\[nt'\"\\])'

%%

 /* ---------------- comments (ignored, counted) ---------------- */
"//".*                  { c_com++; }
"##".*                  { c_com++; }

 /* ---------------- whitespace / line tracking ----------------- */
\n                      { line++; }
[ \t\r]+                { /* skip */ }

 /* ---------------- keywords (16) : BEFORE identifiers --------- */
"if"|"else"|"while"|"for"|"return"|"int"|"void"|"print"|"shuru"|"khatam"|"dohrao@"|"kaam"|"bilal$"|"lalib"|"roll15#"|"lib_6@" {
                          c_kw++; emit("KEYWORD", yytext, NULL); }

 /* ---------------- boolean literals & predefined constants ---- */
"haan$"|"nahi$"         { c_bc++; emit("BOOLEAN", yytext, NULL); }
"LIMIT@"                { c_bc++; emit("CONST_LIMIT", yytext, NULL); }
"PIB#"                  { c_bc++; emit("CONST_PI", yytext, NULL); }

 /* ---------------- identifiers -------------------------------- */
{IDENT}                 { char a[32]; c_id++;
                          snprintf(a, sizeof a, "[Length=%d]", yyleng);
                          emit("IDENTIFIER", yytext, a); }
 /* any other word (optionally glued to $ @ #) is an invalid identifier */
{WORD}[$@#]?            { report(line, "Invalid Identifier Pattern", yytext, 1); }

 /* ---------------- numbers ------------------------------------ */
[0-9]+                  { char a[48]; c_num++;
                          snprintf(a, sizeof a, "[Value=%llu]", strtoull(yytext, NULL, 10));
                          emit("INTEGER", yytext, a); }
0[bB][01]+              { char a[48]; c_num++;
                          snprintf(a, sizeof a, "[Value=%llu]", strtoull(yytext + 2, NULL, 2));
                          emit("BINARY", yytext, a); }
 /* malformed: digits glued to letters (0b1021, 0b, 0xG5, 25abc) */
[0-9]+[A-Za-z_][A-Za-z0-9_.]*   { report(line, "Malformed Number", yytext, 1); }
 /* malformed: a decimal point is not part of this language (25.75, 45..7) */
[0-9]+"."[A-Za-z0-9_.]*         { report(line, "Malformed Number", yytext, 1); }

 /* ---------------- operators (exactly 5) ---------------------- */
"<~>"                   { c_op++; emit("CUSTOM_OP", yytext, NULL); }
"<~"~+">"?              { report(line, "Invalid Custom Operator", yytext, 1); }
"<~"                    { report(line, "Incomplete Custom Operator", yytext, 1); }
"~"                     { report(line, "Incomplete Custom Operator", yytext, 1); }
"=>"                    { c_op++; emit("MULTI_OP", yytext, NULL); }
"+"                     { c_op++; emit("ARITH_OP", yytext, NULL); }
"<"                     { c_op++; emit("REL_OP", yytext, NULL); }
"="                     { c_op++; emit("ASSIGN_OP", yytext, NULL); }

 /* ---------------- punctuation -------------------------------- */
[(){};,]                { c_punc++; emit("PUNCTUATION", yytext, NULL); }

 /* ---------------- character literals ------------------------- */
{CHARLIT}               { c_str++; emit("CHAR", yytext, "[Length=1]"); }
'[^'\n]*'?              { report(line, "Invalid Character Literal", yytext, 1); }

 /* ---------------- string literals ---------------------------- */
\"                      { str_begin(); BEGIN(STR); }

<STR>\"                 { raw_add("\""); BEGIN(INITIAL);
                          if (str_bad) { /* escape error already reported */ }
                          else if (visible < MIN_VISIBLE)
                              report(str_line, "String Too Short (needs >= 1 visible character)", rawbuf, 0);
                          else { char a[32]; c_str++;
                                 snprintf(a, sizeof a, "[Length=%d]", declen);
                                 emit("STRING", rawbuf, a); } }
<STR>\\[nt\"\\]         { raw_add(yytext); declen++;
                          if (yytext[1] == '"' || yytext[1] == '\\') visible++; }
<STR>\\\n               { report(str_line, "Unterminated String", rawbuf, 0);
                          BEGIN(INITIAL); line++; }
<STR>\\.                { raw_add(yytext); str_bad = 1;
                          report(line, "Invalid Escape Sequence", yytext, 1); }
<STR>[^\\\"\n]+         { raw_add(yytext);
                          for (int i = 0; i < yyleng; i++) {
                              declen++;
                              if (!isspace((unsigned char)yytext[i])) visible++;
                          } }
<STR>\n                 { report(str_line, "Unterminated String", rawbuf, 0);
                          BEGIN(INITIAL); line++; }
<STR><<EOF>>            { report(str_line, "Unterminated String", rawbuf, 0);
                          BEGIN(INITIAL); yyterminate(); }
<STR>\\                 { /* lone backslash at EOF */ }

 /* ---------------- anything else ------------------------------ */
.                       { report(line, "Unknown Symbol", yytext, 1); }

%%

static void summary(FILE *f) {
    fprintf(f, "========== TOKEN SUMMARY ==========\n");
    fprintf(f, "Keywords                    : %d\n", c_kw);
    fprintf(f, "Identifiers                 : %d\n", c_id);
    fprintf(f, "Numeric literals            : %d\n", c_num);
    fprintf(f, "String/Character literals   : %d\n", c_str);
    fprintf(f, "Boolean literals/constants  : %d\n", c_bc);
    fprintf(f, "Operators                   : %d\n", c_op);
    fprintf(f, "Punctuations                : %d\n", c_punc);
    fprintf(f, "Comments ignored            : %d\n", c_com);
    fprintf(f, "Lexical errors              : %d\n", c_err);
    fprintf(f, "Lines scanned               : %d\n", line);
}

int main(int argc, char **argv) {
    char name[512];
    const char *pre = (argc > 2) ? argv[2] : "";
    if (argc < 2) { fprintf(stderr, "Usage: %s <source-file> [output_prefix]\n", argv[0]); return 1; }
    yyin = fopen(argv[1], "r");
    if (!yyin) { perror(argv[1]); return 1; }
    snprintf(name, sizeof name, "%stokens.txt",  pre); ftok = fopen(name, "w");
    snprintf(name, sizeof name, "%serrors.txt",  pre); ferr = fopen(name, "w");
    snprintf(name, sizeof name, "%ssummary.txt", pre); fsum = fopen(name, "w");
    if (!ftok || !ferr || !fsum) { perror("output files"); return 1; }

    yylex();

    putchar('\n');
    summary(stdout);
    summary(fsum);
    fclose(ftok); fclose(ferr); fclose(fsum); fclose(yyin);
    return 0;
}
