///|
/// 词法分析器测试。对应 Java 版 `LexerTest`。

///|
fn expect_tokens(input : String, expected : Array[Token]) -> Unit raise Error {
  assert_true(tokenize(input) == expected)
}

///|
fn tokenize(input : String) -> Array[Token] raise @exc.LexicalError {
  tokenize_mode(input, Idle)
}

///|
fn tokenize_mode(
  input : String,
  mode : Mode,
) -> Array[Token] raise @exc.LexicalError {
  let tokens : Array[Token] = Array::new()
  let mut ctx = set_mode(parse_context(input, "<test>", Map::new()), mode)
  while true {
    let (tok, ctx1) = next_token(ctx)
    tokens.push(tok)
    if tok.kind() == EOI {
      break
    }
    ctx = ctx1
  }
  tokens
}

///|
fn got_eoi() -> Token {
  Token::eoi(@source.nil_sentinel())
}

///|
/// 若词法分析出错则返回 `None`（对应 Java 版 `assertThrows`）。
fn fail_to_tokenize(input : String) -> Array[Token]? {
  Some(tokenize(input)) catch {
    _ => None
  }
}

///|
test "test empty input" {
  expect_tokens("", [got_eoi()])
}

///|
test "test whitespace only" {
  expect_tokens("   \n\t  ", [got_eoi()])
}

///|
test "test identifier" {
  expect_tokens("foo bar_baz x'", [
    Token::ident("foo", @source.nil_sentinel()),
    Token::ident("bar_baz", @source.nil_sentinel()),
    Token::ident("x'", @source.nil_sentinel()),
    got_eoi(),
  ])
}

///|
test "test keywords" {
  expect_tokens(
    "forall Axiom Postulate Assumption Definition Theorem Lemma Conjecture Corollary Hypothesis Proposition Check Notation Macro",
    [
      Token::sym(Forall, "forall", @source.nil_sentinel()),
      Token::sym(KWAxiom, "Axiom", @source.nil_sentinel()),
      Token::sym(KWPostulate, "Postulate", @source.nil_sentinel()),
      Token::sym(KWAssumption, "Assumption", @source.nil_sentinel()),
      Token::sym(KWDefinition, "Definition", @source.nil_sentinel()),
      Token::sym(KWTheorem, "Theorem", @source.nil_sentinel()),
      Token::sym(KWLemma, "Lemma", @source.nil_sentinel()),
      Token::sym(KWConjecture, "Conjecture", @source.nil_sentinel()),
      Token::sym(KWCorollary, "Corollary", @source.nil_sentinel()),
      Token::sym(KWHypothesis, "Hypothesis", @source.nil_sentinel()),
      Token::sym(KWProposition, "Proposition", @source.nil_sentinel()),
      Token::sym(KWCheck, "Check", @source.nil_sentinel()),
      Token::sym(KWNotation, "Notation", @source.nil_sentinel()),
      Token::sym(KWMacro, "Macro", @source.nil_sentinel()),
      got_eoi(),
    ],
  )
}

///|
test "test fun keyword mode sensitivity" {
  let idleTokens = tokenize_mode("fun", Idle)
  let idleExpected = [Token::ident("fun", @source.nil_sentinel()), got_eoi()]
  assert_true(idleTokens == idleExpected)

  let bvrTokens = tokenize_mode("fun", Bvr)
  let bvrExpected = [
    Token::sym(KWFun, "fun", @source.nil_sentinel()),
    got_eoi(),
  ]
  assert_true(bvrTokens == bvrExpected)
}

///|
test "test symbols" {
  expect_tokens("( ) . , : := -> => ?? _ Type", [
    Token::sym(LParen, "(", @source.nil_sentinel()),
    Token::sym(RParen, ")", @source.nil_sentinel()),
    Token::sym(Dot, ".", @source.nil_sentinel()),
    Token::sym(Comma, ",", @source.nil_sentinel()),
    Token::sym(Colon, ":", @source.nil_sentinel()),
    Token::sym(ColonEq, ":=", @source.nil_sentinel()),
    Token::sym(Arrow, "->", @source.nil_sentinel()),
    Token::sym(DArrow, "=>", @source.nil_sentinel()),
    Token::sym(DQues, "??", @source.nil_sentinel()),
    Token::sym(Underscore, "_", @source.nil_sentinel()),
    Token::sym(Univ, "Type", @source.nil_sentinel()),
    got_eoi(),
  ])
}

///|
test "test natural numbers" {
  expect_tokens("0 42 12345678901234567890", [
    Token::nat(@bigint.BigInt::from_int(0), "0", @source.nil_sentinel()),
    Token::nat(@bigint.BigInt::from_int(42), "42", @source.nil_sentinel()),
    Token::nat(
      @bigint.parse_bigint("12345678901234567890"),
      "12345678901234567890",
      @source.nil_sentinel(),
    ),
    got_eoi(),
  ])
}

///|
test "test string literals" {
  expect_tokens("\"hello\" \"world\"", [
    Token::string_token("hello", "\"hello\"", @source.nil_sentinel()),
    Token::string_token("world", "\"world\"", @source.nil_sentinel()),
    got_eoi(),
  ])
}

///|
test "test string escape sequences" {
  expect_tokens(
    "\"hello\\nworld\" \"tab\\there\" \"quote\\\"inside\" \"backslash\\\\end\"",
    [
      Token::string_token(
        "hello\nworld",
        "\"hello\\nworld\"",
        @source.nil_sentinel(),
      ),
      Token::string_token("tab\there", "\"tab\\there\"", @source.nil_sentinel()),
      Token::string_token(
        "quote\"inside",
        "\"quote\\\"inside\"",
        @source.nil_sentinel(),
      ),
      Token::string_token(
        "backslash\\end",
        "\"backslash\\\\end\"",
        @source.nil_sentinel(),
      ),
      got_eoi(),
    ],
  )
}

///|
test "test block comment" {
  expect_tokens("foo (* this is a comment *) bar", [
    Token::ident("foo", @source.nil_sentinel()),
    Token::ident("bar", @source.nil_sentinel()),
    got_eoi(),
  ])
}

///|
test "test multiple comments" {
  expect_tokens("(* first *) foo (* second *) (* third *) bar", [
    Token::ident("foo", @source.nil_sentinel()),
    Token::ident("bar", @source.nil_sentinel()),
    got_eoi(),
  ])
}

///|
test "test unclosed comment" {
  assert_true(fail_to_tokenize("(* unclosed comment").is_empty())
}

///|
test "test unclosed string" {
  assert_true(fail_to_tokenize("\"unclosed string").is_empty())
}

///|
test "test newline in string" {
  assert_true(fail_to_tokenize("\"hello\nworld\"").is_empty())
}

///|
test "test unknown escape sequence" {
  assert_true(fail_to_tokenize("\"hello\\x\"").is_empty())
}

///|
test "test source location" {
  let ctx = parse_context("foo\nbar", "<test>", Map::new())

  let (tok1, ctx1) = next_token(ctx)
  assert_true(tok1.loc().valid())
  assert_true(tok1.loc().line() == 1)
  assert_true(tok1.loc().column() == 1)

  let (tok2, _) = next_token(ctx1)
  assert_true(tok2.loc().valid())
  assert_true(tok2.loc().line() == 2)
  assert_true(tok2.loc().column() == 1)
}

///|
test "test operator chars" {
  expect_tokens("+ - ++ --", [
    Token::ident("+", @source.nil_sentinel()),
    Token::ident("-", @source.nil_sentinel()),
    Token::ident("++", @source.nil_sentinel()),
    Token::ident("--", @source.nil_sentinel()),
    got_eoi(),
  ])
}

///|
test "test hole tokens" {
  expect_tokens("?? _", [
    Token::sym(DQues, "??", @source.nil_sentinel()),
    Token::sym(Underscore, "_", @source.nil_sentinel()),
    got_eoi(),
  ])
}

///|
/// 审计复现：U+3000 是 Java 词法空白，U+2603 在 Java 中也不是标识符字符。
test "port audit: Unicode whitespace and symbols become identifiers" {
  let (with_space, _) = next_token(parse_context(
    "Check\u{3000}Type.", "<test>", Map::new(),
  ))
  assert_true(with_space.kind() == Ident)
  assert_eq(with_space.lexeme(), "Check\u{3000}Type")
  let (symbol, _) = next_token(parse_context("\u{2603}", "<test>", Map::new()))
  assert_true(symbol.kind() == Ident)
}
