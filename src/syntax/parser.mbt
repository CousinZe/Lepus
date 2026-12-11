///|
/// 语法分析器。对应 Java 版 `Parser`（static-only class → 顶层函数）。
///
/// 约定：所有 `parse*` 函数返回 `(结果, 前进后的上下文)`；错误统一以
/// `@exc.LexicalError` / `@exc.ParseError` 抛出，签名泛化为 `raise Error`。

///|
fn parse_error(loc : @source.SourceLoc, message : String) -> @exc.ParseError {
  @exc.ParseError(@exc.make_exc(loc, message))
}

///|
/// ```bnf
/// program ::= command*
/// ```
pub fn parse_program(ctx : ParseContext) -> Program raise Error {
  let commands : Array[Command] = Array::new()
  let mut ctx = ctx
  while true {
    let (cmd, ctx1) = parse_command(ctx)
    ctx = ctx1
    if cmd.is_empty() {
      break
    }
    commands.push(cmd.unwrap())
  }
  program_of(commands)
}

///|
/// ```bnf
/// command ::= axiom | check | definition | notation | macro
/// ```
pub fn parse_command(
  ctx : ParseContext,
) -> (Command?, ParseContext) raise Error {
  let (tok, ctx1) = next_token(ctx)
  if tok.kind() == EOI {
    return (None, ctx1)
  }

  let command_start : Array[Kind] = [
    KWAxiom,
    KWPostulate,
    KWAssumption,
    KWCheck,
    KWDefinition,
    KWTheorem,
    KWLemma,
    KWConjecture,
    KWCorollary,
    KWHypothesis,
    KWProposition,
    KWNotation,
    KWMacro,
  ]

  match tok.kind() {
    KWAxiom | KWPostulate | KWAssumption => {
      let (cmd, ctx2) = parse_axiom(tok, ctx1)
      (Some(cmd), ctx2)
    }
    KWCheck => {
      let (cmd, ctx2) = parse_check(tok, ctx1)
      (Some(cmd), ctx2)
    }
    KWDefinition
    | KWTheorem
    | KWLemma
    | KWConjecture
    | KWCorollary
    | KWHypothesis
    | KWProposition => {
      let (cmd, ctx2) = parse_definition(tok, ctx1)
      (Some(cmd), ctx2)
    }
    KWNotation => {
      let (cmd, ctx2) = parse_notation(tok, ctx1)
      (Some(cmd), ctx2)
    }
    KWMacro => {
      let (cmd, ctx2) = parse_macro(tok, ctx1)
      (Some(cmd), ctx2)
    }
    _ => raise expected_any_of_got(tok, command_start)
  }
}

///|
/// ```bnf
/// expr ::= fun | pi | ann
/// ```
pub fn parse_expr(ctx : ParseContext) -> (Expr, ParseContext) raise Error {
  let originalMode = ctx.mode()
  let ctx = if originalMode == Mode::Bvr {
    ctx
  } else {
    set_mode(ctx, Mode::Bvr)
  }
  let (expr, ctx1) = parse_expr_impl(ctx)
  let ctx2 = if originalMode == Mode::Bvr {
    ctx1
  } else {
    set_mode(ctx1, originalMode)
  }
  (expr, ctx2)
}

///|
fn parse_expr_impl(ctx : ParseContext) -> (Expr, ParseContext) raise Error {
  let (tok, ctx1) = next_token(ctx)
  match tok.kind() {
    KWFun => parse_fun(tok, ctx1)
    Forall => parse_pi(tok, ctx1)
    _ => parse_ann(ctx)
  }
}

///|
/// ```bnf
/// axiom ::= axiom-keyword identifier+ ":" expr "."
/// ```
fn parse_axiom(
  axiomTok : Token,
  ctx : ParseContext,
) -> (Command, ParseContext) raise Error {
  let (names, ctx1) = parse_ident_list(ctx, false)
  let (colon, ctx2) = expect_consume(ctx1, Colon)
  let (type__, ctx3) = parse_expr(ctx2)
  let (dot, ctx4) = expect_consume(ctx3, Dot)
  (Axiom(names, type__, axiomTok, colon, dot), ctx4)
}

///|
/// ```bnf
/// check ::= "Check" expr "."
/// ```
fn parse_check(
  checkTok : Token,
  ctx : ParseContext,
) -> (Command, ParseContext) raise Error {
  let (expr, ctx1) = parse_expr(ctx)
  let (dot, ctx2) = expect_consume(ctx1, Dot)
  (Check(expr, checkTok, dot), ctx2)
}

///|
/// ```bnf
/// definition ::= definition-keyword identifier param-group* ":" expr ":=" expr "."
/// ```
fn parse_definition(
  defTok : Token,
  ctx : ParseContext,
) -> (Command, ParseContext) raise Error {
  let (name, ctx1) = expect_consume(ctx, Ident)
  let (paramGroups, ctx2) = parse_param_group_list(ctx1)
  let (colon, ctx3) = expect_consume(ctx2, Colon)
  let (type__, ctx4) = parse_expr(ctx3)
  let (assign, ctx5) = expect_consume(ctx4, ColonEq)
  let (body, ctx6) = parse_expr(ctx5)
  let (dot, ctx7) = expect_consume(ctx6, Dot)
  (
    Definition(name, paramGroups, type__, body, defTok, colon, assign, dot),
    ctx7,
  )
}

///|
/// ```bnf
/// notation ::= "Notation" assoc prec "(" identifier ")" ":=" expr "."
/// ```
fn parse_notation(
  notationTok : Token,
  ctx : ParseContext,
) -> (Command, ParseContext) raise Error {
  let (assocToken, ctx1) = expect_consume(ctx, Ident)
  let assoc = parse_assoc(assocToken)

  let (precToken, ctx2) = expect_consume(ctx1, LitNat)
  let value = precToken.nat_value()
  let prec = if value.compare_int(2147483647) > 0 ||
    value.compare_int(-2147483648) < 0 {
    raise parse_error(
      precToken.loc(),
      "Precedence value out of range: \{value}",
    )
  } else {
    @bigint.BigInt::to_int(value)
  }

  let (lParen, ctx3) = expect_consume(ctx2, LParen)
  let (name, ctx4) = expect_consume(ctx3, Ident)
  let (rParen, ctx5) = expect_consume(ctx4, RParen)
  let (assign, ctx6) = expect_consume(ctx5, ColonEq)
  let (expr, ctx7) = parse_expr(ctx6)
  let (dot, ctx8) = expect_consume(ctx7, Dot)
  (
    Notation(
      name, assoc, prec, expr, notationTok, assocToken, lParen, rParen, assign, dot,
    ),
    ctx8,
  )
}

///|
/// ```bnf
/// macro ::= "Macro" identifier ("(" identifier+ ")")? ":=" expr "."
/// ```
fn parse_macro(
  macroTok : Token,
  ctx : ParseContext,
) -> (Command, ParseContext) raise Error {
  let (name, ctx1) = expect_consume(ctx, Ident)

  let params : Array[Token] = Array::new()
  let (peek, peekCtx) = next_token(ctx1)
  let (delim, ctx2) = if peek.kind() == LParen {
    let (idlist, c1) = parse_ident_list(peekCtx, false)
    params.append(idlist)
    let (rparen, c2) = expect_consume(c1, RParen)
    (Some((peek, rparen)), c2)
  } else {
    (None, ctx1)
  }
  let (lparen, rparen) = match delim {
    Some((l, r)) => (Some(l), Some(r))
    None => (None, None)
  }

  let (assign, ctx3) = expect_consume(ctx2, ColonEq)
  let (body, ctx4) = parse_expr(ctx3)
  let (dot, ctx5) = expect_consume(ctx4, Dot)
  (Macro(name, params, body, macroTok, lparen, rparen, assign, dot), ctx5)
}

///|
/// ```bnf
/// fun ::= "fun" param-group+ "=>" expr
///       | "fun" simple-param-group "=>" expr
/// ```
fn parse_fun(
  funTok : Token,
  ctx : ParseContext,
) -> (Expr, ParseContext) raise Error {
  let (peek, _) = next_token(ctx)
  let (paramGroups, ctx1) = if peek.kind() == LParen || peek.kind() == LBrace {
    parse_param_group_list(ctx)
  } else {
    let (group, c1) = parse_simple_param_group(ctx)
    ([group], c1)
  }

  let (arrow, ctx2) = expect_consume(ctx1, DArrow)
  let (body, ctx3) = parse_expr_impl(ctx2)
  (Fun(paramGroups, body, funTok, arrow), ctx3)
}

///|
/// ```bnf
/// pi ::= "forall" param-group "," expr
/// ```
fn parse_pi(
  piTok : Token,
  ctx : ParseContext,
) -> (Expr, ParseContext) raise Error {
  let (startTok, startCtx) = next_token(ctx)
  let (paramGroup, ctx1) = if startTok.kind() == LParen ||
    startTok.kind() == LBrace {
    parse_param_group(startTok, startCtx)
  } else {
    parse_simple_param_group(ctx)
  }
  check_name_shadowing(paramGroup)

  let (comma, ctx2) = expect_consume(ctx1, Comma)
  let (body, ctx3) = parse_expr_impl(ctx2)
  (Pi(paramGroup, body, piTok, comma), ctx3)
}

///|
/// ```bnf
/// ann ::= arrow (":" expr)?
/// ```
fn parse_ann(ctx : ParseContext) -> (Expr, ParseContext) raise Error {
  let (expr, ctx1) = parse_arrow(ctx)
  let (peek, peekCtx) = next_token(ctx1)
  if peek.kind() == Colon {
    let (ann, ctx2) = parse_expr_impl(peekCtx)
    return (Ann(expr, ann, peek), ctx2)
  }
  (expr, ctx1)
}

///|
/// ```bnf
/// arrow ::= term ("->" arrow)?
/// ```
fn parse_arrow(ctx : ParseContext) -> (Expr, ParseContext) raise Error {
  let (left, ctx1) = parse_term(ctx)
  let (peek, peekCtx) = next_token(ctx1)
  if peek.kind() == Arrow {
    let (right, ctx2) = parse_arrow(peekCtx)
    return (Arrow(left, right, peek), ctx2)
  }
  (left, ctx1)
}

///|
/// ```bnf
/// term ::= app binary-tail*
/// binary-tail ::= op app
/// ```
///
/// Pratt parsing with operator precedence.
fn parse_term(ctx : ParseContext) -> (Expr, ParseContext) raise Error {
  parse_term_with_min_prec(ctx, -2147483648)
}

///|
fn parse_term_with_min_prec(
  ctx : ParseContext,
  minPrec : Int32,
) -> (Expr, ParseContext) raise Error {
  let (left0, ctx0) = parse_app(ctx)
  let mut left = left0
  let mut ctx = ctx0

  while true {
    let (tok, peekCtx) = next_token(ctx)
    if tok.kind() != Infix {
      break
    }
    let op = tok.infix_op()
    if op.prec < minPrec {
      break
    }
    ctx = peekCtx

    let nextMinPrec = match op.assoc {
      Left => op.prec + 1
      Right => op.prec
    }

    let (right, ctx1) = parse_term_with_min_prec(ctx, nextMinPrec)
    left = App(Var(tok), [Explicit(left), Explicit(right)], true)
    ctx = ctx1
  }

  (left, ctx)
}

///|
/// ```bnf
/// app ::= atom arg*
/// arg ::= atom | "{" expr "}" | "{" identifier "=" expr "}"
/// ```
fn parse_app(ctx : ParseContext) -> (Expr, ParseContext) raise Error {
  let (func, ctx0) = parse_atom(ctx)
  let mut ctx = ctx0
  let args : Array[Argument] = Array::new()

  while true {
    let (tok, peekCtx) = next_token(ctx)
    if tok.kind() == LBrace {
      let (arg, ctx1) = parse_implicit_arg(tok, peekCtx)
      args.push(arg)
      ctx = ctx1
    } else if is_atom_start(tok) {
      let (argExpr, ctx1) = parse_atom(ctx)
      args.push(Explicit(argExpr))
      ctx = ctx1
    } else {
      break
    }
  }

  if args.is_empty() {
    return (func, ctx)
  }
  (App(func, args, false), ctx)
}

///|
/// ```bnf
/// implicit-arg ::= "{" expr "}" | "{" identifier "=" expr "}"
/// ```
fn parse_implicit_arg(
  lbrace : Token,
  ctx : ParseContext,
) -> (Argument, ParseContext) raise Error {
  let (first, firstCtx) = next_token(ctx)
  if first.kind() == Ident {
    let (p2, p2Ctx) = next_token(firstCtx)
    if (p2.kind() == Infix || p2.kind() == Ident) && p2.lexeme() == "=" {
      let (expr, ctx1) = parse_expr_impl(p2Ctx)
      let (rbrace, ctx2) = expect_consume(ctx1, RBrace)
      return (NamedImplicit(first, expr, lbrace, rbrace, p2), ctx2)
    }
  }

  let (expr, ctx1) = parse_expr_impl(ctx)
  let (rbrace, ctx2) = expect_consume(ctx1, RBrace)
  (Implicit(expr, lbrace, rbrace), ctx2)
}

///|
fn is_atom_start(tok : Token) -> Bool {
  match tok.kind() {
    Univ | Ident | LitNat | LitString | DQues | Underscore | LParen => true
    _ => false
  }
}

///|
/// ```bnf
/// atom ::= univ | lit | hole | paren | identifier
/// ```
fn parse_atom(ctx : ParseContext) -> (Expr, ParseContext) raise Error {
  let (tok, ctx1) = next_token(ctx)
  match tok.kind() {
    Univ => (Univ(tok), ctx1)
    Ident => (Var(tok), ctx1)
    LitNat | LitString => (Lit(tok), ctx1)
    DQues | Underscore => (Hole(tok), ctx1)
    LParen => {
      let (inner, ctx2) = parse_expr_impl(ctx1)
      let (rparen, ctx3) = expect_consume(ctx2, RParen)
      (Paren(inner, tok, rparen), ctx3)
    }
    _ =>
      raise parse_error(
        tok.loc(),
        "此处需要表达式，遇到记号 \{kind_name(tok.kind())}",
      )
  }
}

///|
/// 参数组序列：`( … )` / `{ … }` 起始，直到不再是参数组为止。
fn parse_param_group_list(
  ctx : ParseContext,
) -> (Array[ParamGroup], ParseContext) raise Error {
  let paramGroups : Array[ParamGroup] = Array::new()
  let mut ctx = ctx
  while true {
    let (tok, peekCtx) = next_token(ctx)
    if tok.kind() != LParen && tok.kind() != LBrace {
      check_name_shadowing_multiple(paramGroups)
      return (paramGroups, ctx)
    }
    let (group, ctx1) = parse_param_group(tok, peekCtx)
    paramGroups.push(group)
    ctx = ctx1
  }
  abort("unreachable")
}

///|
fn parse_param_group(
  startToken : Token,
  ctx : ParseContext,
) -> (ParamGroup, ParseContext) raise Error {
  let (names, ctx1) = parse_ident_list(ctx, true)
  let (colonOrEnd, colonOrEndCtx) = next_token(ctx1)
  if colonOrEnd.kind() != Colon {
    let expectedEnd = match_token(startToken.kind())
    if colonOrEnd.kind() != expectedEnd {
      raise expected_any_of_got(colonOrEnd, [Colon, expectedEnd])
    }
    return (
      {
        names,
        type_ann: None,
        colon: None,
        delim: Some((startToken, colonOrEnd)),
      },
      colonOrEndCtx,
    )
  }

  let (type__, ctx2) = parse_expr(colonOrEndCtx)
  let (end, ctx3) = expect_consume(ctx2, match_token(startToken.kind()))
  (
    {
      names,
      type_ann: Some(type__),
      colon: Some(colonOrEnd),
      delim: Some((startToken, end)),
    },
    ctx3,
  )
}

///|
/// ```bnf
/// simple-param-group ::= identifier+ type-ann?
/// ```
fn parse_simple_param_group(
  ctx : ParseContext,
) -> (ParamGroup, ParseContext) raise Error {
  let (names, ctx1) = parse_ident_list(ctx, true)
  let (colonOrEnd, colonOrEndCtx) = next_token(ctx1)
  if colonOrEnd.kind() != Colon {
    let group : ParamGroup = {
      names,
      type_ann: None,
      colon: None,
      delim: None,
    }
    check_name_shadowing_multiple([group])
    return (group, ctx1)
  }
  let (type__, ctx2) = parse_expr_impl(colonOrEndCtx)
  let group : ParamGroup = {
    names,
    type_ann: Some(type__),
    colon: Some(colonOrEnd),
    delim: None,
  }
  check_name_shadowing_multiple([group])
  (group, ctx2)
}

///|
/// 检查分组间与分组内的形式参数重名。对应 Java 版 `checkNameShadowing`。
fn check_name_shadowing_multiple(
  groups : Array[ParamGroup],
) -> Unit raise Error {
  let usedNames : Map[String, Token] = Map::new()
  for group in groups {
    for nameTok in group.names() {
      let lexeme = nameTok.lexeme()
      if lexeme == "_" {
        continue
      }
      match usedNames.get(lexeme) {
        Some(existing) =>
          raise @exc.add_trace(
            parse_error(
              nameTok.loc(),
              "重复定义的形式参数 '\{lexeme}'",
            ),
            existing.loc(),
            "先前定义于此处",
          )
        None => usedNames[lexeme] = nameTok
      }
    }
  }
}

///|
/// 单参数组的影子检查。
fn check_name_shadowing(group : ParamGroup) -> Unit raise Error {
  check_name_shadowing_multiple([group])
}

///|
fn parse_ident_list(
  ctx : ParseContext,
  allowUnderscore : Bool,
) -> (Array[Token], ParseContext) raise Error {
  let idents : Array[Token] = Array::new()
  let mut ctx = ctx
  while true {
    let (tok, ctx1) = next_token(ctx)
    let isIdent = tok.kind() == Ident ||
      (allowUnderscore && tok.kind() == Underscore)
    if isIdent {
      idents.push(tok)
      ctx = ctx1
      continue
    }
    if idents.is_empty() {
      raise parse_error(
        tok.loc(),
        "此处需要标识符，遇到记号 \{kind_name(tok.kind())}",
      )
    }
    return (idents, ctx)
  }
  abort("unreachable")
}

///|
fn expect_consume(
  ctx : ParseContext,
  expected : Kind,
) -> (Token, ParseContext) raise Error {
  let (got, ctx1) = next_token(ctx)
  if got.kind() != expected {
    raise parse_error(
      got.loc(),
      "此处需要 \{kind_name(expected)}，遇到 \{kind_name(got.kind())}",
    )
  }
  (got, ctx1)
}

///|
/// 拼接“此处需要 A 或 B，遇到 C”提示。对应 Java 版 `expectedAnyOfGot`。
fn expected_any_of_got(got : Token, expected : Array[Kind]) -> @exc.ParseError {
  let sb = StringBuilder()
  for i, kind in expected {
    sb.write_string(kind_name(kind))
    if i < expected.length() - 2 {
      sb.write_string(", ")
    } else if i == expected.length() - 2 {
      sb.write_string(" 或 ")
    }
  }
  parse_error(got.loc(), "此处需要 \{sb}，遇到 \{kind_name(got.kind())}")
}

///|
fn match_token(startKind : Kind) -> Kind {
  match startKind {
    LParen => RParen
    LBracket => RBracket
    LBrace => RBrace
    _ =>
      abort(
        "Parser.match_token: 没有对应的右括号 - \{kind_name(startKind)}",
      )
  }
}

///|
fn parse_assoc(tok : Token) -> Assoc raise Error {
  match tok.lexeme() {
    "left" => Left
    "right" => Right
    _ =>
      raise @exc.add_trace_nil(
        parse_error(
          tok.loc(),
          "结合性必须是 'left' 或者 'right'，遇到 '\{tok.lexeme()}'",
        ),
        "注：Petrel 不支持无结合性运算符，请使用类型系统约束运算符使用",
      )
  }
}
