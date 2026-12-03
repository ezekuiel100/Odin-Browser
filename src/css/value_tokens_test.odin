package css

import "core:testing"

@(test)
value_tokens_numeric_and_boundaries :: proc(t: ^testing.T) {
    source:=`-1.2e+3px +.5% 12/**/px url(a\ b) url("a b") #abc @media calc(1px)`
    l:=Tokenizer{source=source}
    expected:=[]Value_Token_Kind{.Dimension,.Percentage,.Number,.Ident,.URL,.Function,.String,.Delim,.Hash,.At_Keyword,.Function,.Dimension,.Delim}
    for kind in expected {
        token:=next_value_token(&l)
        for token.kind==.Space || token.kind==.Comment do token=next_value_token(&l)
        testing.expect_value(t,token.kind,kind)
        testing.expect(t,token.end>token.start)
    }
    testing.expect_value(t,next_value_token(&l).kind,Value_Token_Kind.EOF)
    for source in ([]string{`url(a b)`,`url(a"b)`,`url(a(b)`}) {
        scan:=Tokenizer{source=source}
        testing.expect_value(t,next_value_token(&scan).kind,Value_Token_Kind.Bad)
    }
    testing.expect(t,property_initial_independent(`url("theme.png")`))
    testing.expect(t,!property_initial_independent(`calc(1px + 2em)`))
    testing.expect(t,!property_initial_independent(`current\43 olor`))
    scan:=Tokenizer{source="1..2 1e-2px"}
    testing.expect_value(t,next_value_token(&scan).kind,Value_Token_Kind.Number)
    testing.expect_value(t,next_value_token(&scan).kind,Value_Token_Kind.Delim)
    testing.expect_value(t,next_value_token(&scan).kind,Value_Token_Kind.Number)
    testing.expect_value(t,next_value_token(&scan).kind,Value_Token_Kind.Space)
    testing.expect_value(t,next_value_token(&scan).kind,Value_Token_Kind.Dimension)
}

@(test)
property_syntax_boundaries :: proc(t: ^testing.T) {
    for syntax in ([]string{"", "<length> +", "<color> #", "<transform-list>+", "<transform-list>#", "INITIAL", "Inherit", `\69 nitial`, "<number>||auto", "* | auto"}) do testing.expectf(t,!property_syntax_valid(syntax),"accepted %s",syntax)
    for syntax in ([]string{" * ", "<length>+", "<color>#", "<transform-list>", "<number> | auto", `\61 uto`}) do testing.expectf(t,property_syntax_valid(syntax),"rejected %s",syntax)
    testing.expect(t,!property_value_matches("","1"))
    testing.expect(t,property_value_matches(" * ","red"))
    testing.expect(t,property_value_matches(`\61 uto`,"auto"))
}
