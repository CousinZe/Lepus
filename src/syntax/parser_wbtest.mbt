///|
/// 语法分析器测试。对应 Java 版 `ParserTest`。

///|
fn test_parse_program(input : String) -> Program raise Error {
  parse_program(parse_context(input, "<test>", Map::new()))
}

///|
fn test_parse_command(input : String) -> Command raise Error {
  let (cmd, _) = parse_command(parse_context(input, "<test>", Map::new()))
  cmd.unwrap()
}

///|
fn test_parse_expr(input : String) -> Expr raise Error {
  let (expr, _) = parse_expr(parse_context(input, "<test>", Map::new()))
  expr
}

///|
/// 若命令解析失败则返回 `true`（对应 Java 版 `assertThrows`）。
fn fails_to_parse_command(input : String) -> Bool {
  try {
    let _ = test_parse_command(input)
    false
  } catch {
    _ => true
  }
}

///|
/// 若表达式解析失败则返回 `true`。
fn fails_to_parse_expr(input : String) -> Bool {
  try {
    let _ = test_parse_expr(input)
    false
  } catch {
    _ => true
  }
}

///|
test "expression test univ" {
  match test_parse_expr("Type") {
    Univ(_) => ()
    _ => abort("expected Univ")
  }
}

///|
test "expression test var" {
  match test_parse_expr("x") {
    Var(name) => assert_true(name.lexeme() == "x")
    _ => abort("expected Var")
  }
}

///|
test "expression test nat literal" {
  match test_parse_expr("42") {
    Lit(_) => ()
    _ => abort("expected Lit")
  }
}

///|
test "expression test string literal" {
  match test_parse_expr("\"hello\"") {
    Lit(_) => ()
    _ => abort("expected Lit")
  }
}

///|
test "expression test string literal round trip" {
  let sources = ["\"abc\"", "\"\"", "\"a\\\"b\\\\c\\n\\t\""]
  for source in sources {
    let lit = match test_parse_expr(source) {
      Lit(tok) => tok
      _ => abort("expected Lit")
    }
    let printed = lit.to_string()
    assert_true(printed == source)
    match test_parse_expr(printed) {
      Lit(tok2) => assert_true(tok2 == lit)
      _ => abort("expected Lit after round trip")
    }
  }
}

///|
test "expression test hole" {
  for input in ["_", "??"] {
    match test_parse_expr(input) {
      Hole(_) => ()
      _ => abort("expected Hole: " + input)
    }
  }
}

///|
test "expression test paren" {
  match test_parse_expr("(x)") {
    Paren(inner, _, _) =>
      match inner {
        Var(_) => ()
        _ => abort("expected Var inside Paren")
      }
    _ => abort("expected Paren")
  }
}

///|
test "expression test nested paren" {
  match test_parse_expr("((x))") {
    Paren(inner, _, _) =>
      match inner {
        Paren(_, _, _) => ()
        _ => abort("expected nested Paren")
      }
    _ => abort("expected Paren")
  }
}

///|
test "arrow test simple arrow" {
  match test_parse_expr("A -> B") {
    Arrow(from, to, _) => {
      match from {
        Var(_) => ()
        _ => abort("expected Var from")
      }
      match to {
        Var(_) => ()
        _ => abort("expected Var to")
      }
    }
    _ => abort("expected Arrow")
  }
}

///|
test "arrow test chained arrow" {
  match test_parse_expr("A -> B -> C") {
    Arrow(from, to, _) => {
      match from {
        Var(_) => ()
        _ => abort("expected Var from")
      }
      match to {
        Arrow(_, _, _) => ()
        _ => abort("expected Arrow to")
      }
    }
    _ => abort("expected Arrow")
  }
}

///|
test "arrow test arrow from univ" {
  match test_parse_expr("Type -> Type") {
    Arrow(from, to, _) => {
      match from {
        Univ(_) => ()
        _ => abort("expected Univ from")
      }
      match to {
        Univ(_) => ()
        _ => abort("expected Univ to")
      }
    }
    _ => abort("expected Arrow")
  }
}

///|
test "annotation test simple ann" {
  match test_parse_expr("x : A") {
    Ann(expr, ann, _) => {
      match expr {
        Var(_) => ()
        _ => abort("expected Var expr")
      }
      match ann {
        Var(_) => ()
        _ => abort("expected Var ann")
      }
    }
    _ => abort("expected Ann")
  }
}

///|
test "annotation test ann with arrow" {
  match test_parse_expr("f : A -> B") {
    Ann(expr, ann, _) => {
      match expr {
        Var(_) => ()
        _ => abort("expected Var expr")
      }
      match ann {
        Arrow(_, _, _) => ()
        _ => abort("expected Arrow ann")
      }
    }
    _ => abort("expected Ann")
  }
}

///|
test "application test simple app" {
  match test_parse_expr("f x") {
    App(func, args, _) => {
      match func {
        Var(name) => assert_true(name.lexeme() == "f")
        _ => abort("expected Var func")
      }
      assert_true(args.length() == 1)
    }
    _ => abort("expected App")
  }
}

///|
test "application test multi arg app" {
  match test_parse_expr("f x y z") {
    App(_, args, _) => assert_true(args.length() == 3)
    _ => abort("expected App")
  }
}

///|
test "application test implicit arg" {
  match test_parse_expr("f {A}") {
    App(_, args, _) => {
      assert_true(args.length() == 1)
      match args[0] {
        Implicit(_, _, _) => ()
        _ => abort("expected Implicit")
      }
    }
    _ => abort("expected App")
  }
}

///|
test "application test named implicit arg" {
  match test_parse_expr("f {x = A}") {
    App(_, args, _) => {
      assert_true(args.length() == 1)
      match args[0] {
        NamedImplicit(name, _, _, _, _) => assert_true(name.lexeme() == "x")
        _ => abort("expected NamedImplicit")
      }
    }
    _ => abort("expected App")
  }
}

///|
test "application test mixed args" {
  match test_parse_expr("f {A} x {y = B}") {
    App(_, args, _) => {
      assert_true(args.length() == 3)
      match args[0] {
        Implicit(_, _, _) => ()
        _ => abort("expected Implicit at 0")
      }
      match args[1] {
        Explicit(_) => ()
        _ => abort("expected Explicit at 1")
      }
      match args[2] {
        NamedImplicit(_, _, _, _, _) => ()
        _ => abort("expected NamedImplicit at 2")
      }
    }
    _ => abort("expected App")
  }
}

///|
test "application test app with paren" {
  match test_parse_expr("f (g x)") {
    App(_, args, _) => {
      assert_true(args.length() == 1)
      match args[0] {
        Explicit(expr) =>
          match expr {
            Paren(_, _, _) => ()
            _ => abort("expected Paren inside arg")
          }
        _ => abort("expected Explicit")
      }
    }
    _ => abort("expected App")
  }
}

///|
test "fun test simple fun" {
  match test_parse_expr("fun x => x") {
    Fun(paramGroups, body, _, _) => {
      assert_true(paramGroups.length() == 1)
      match body {
        Var(_) => ()
        _ => abort("expected Var body")
      }
    }
    _ => abort("expected Fun")
  }
}

///|
test "fun test multiple params" {
  match test_parse_expr("fun x y z => x") {
    Fun(paramGroups, _, _, _) => {
      assert_true(paramGroups.length() == 1)
      assert_true(paramGroups[0].names().length() == 3)
    }
    _ => abort("expected Fun")
  }
}

///|
test "fun test with explicit param group" {
  match test_parse_expr("fun (x : A) => x") {
    Fun(paramGroups, _, _, _) => {
      assert_true(paramGroups.length() == 1)
      assert_true(!paramGroups[0].is_implicit())
    }
    _ => abort("expected Fun")
  }
}

///|
test "fun test with implicit param group" {
  match test_parse_expr("fun {x : A} => x") {
    Fun(paramGroups, _, _, _) => {
      assert_true(paramGroups.length() == 1)
      assert_true(paramGroups[0].is_implicit())
    }
    _ => abort("expected Fun")
  }
}

///|
test "fun test with multiple param groups" {
  match test_parse_expr("fun (x : A) {y : B} (z : C) => x") {
    Fun(paramGroups, _, _, _) => {
      assert_true(paramGroups.length() == 3)
      assert_true(!paramGroups[0].is_implicit())
      assert_true(paramGroups[1].is_implicit())
      assert_true(!paramGroups[2].is_implicit())
    }
    _ => abort("expected Fun")
  }
}

///|
test "fun test with underscore param" {
  match test_parse_expr("fun (_ : A) => x") {
    Fun(_, _, _, _) => ()
    _ => abort("expected Fun")
  }
  match test_parse_expr("fun _ => x") {
    Fun(_, _, _, _) => ()
    _ => abort("expected Fun")
  }
}

///|
test "pi test simple pi" {
  match test_parse_expr("forall x, x") {
    Pi(_, body, _, _) =>
      match body {
        Var(_) => ()
        _ => abort("expected Var body")
      }
    _ => abort("expected Pi")
  }
}

///|
test "pi test with explicit param group" {
  match test_parse_expr("forall (x : A), B") {
    Pi(group, _, _, _) => assert_true(!group.is_implicit())
    _ => abort("expected Pi")
  }
}

///|
test "pi test with implicit param group" {
  match test_parse_expr("forall {x : A}, B") {
    Pi(group, _, _, _) => assert_true(group.is_implicit())
    _ => abort("expected Pi")
  }
}

///|
test "axiom test simple axiom" {
  match test_parse_command("Axiom x : A.") {
    Axiom(names, _, _, _, _) => {
      assert_true(names.length() == 1)
      assert_true(names[0].lexeme() == "x")
    }
    _ => abort("expected Axiom")
  }
}

///|
test "axiom test postulate and assumption" {
  match test_parse_command("Postulate x : A.") {
    Axiom(_, _, _, _, _) => ()
    _ => abort("expected Axiom")
  }
  match test_parse_command("Assumption x y : A.") {
    Axiom(_, _, _, _, _) => ()
    _ => abort("expected Axiom")
  }
}

///|
test "axiom test with arrow type" {
  match test_parse_command("Axiom f : A -> B.") {
    Axiom(_, type__, _, _, _) =>
      match type__ {
        Arrow(_, _, _) => ()
        _ => abort("expected Arrow type")
      }
    _ => abort("expected Axiom")
  }
}

///|
test "check test simple check" {
  match test_parse_command("Check x.") {
    Check(expr, _, _) =>
      match expr {
        Var(_) => ()
        _ => abort("expected Var expr")
      }
    _ => abort("expected Check")
  }
}

///|
test "check test check app" {
  match test_parse_command("Check f x.") {
    Check(expr, _, _) =>
      match expr {
        App(_, _, _) => ()
        _ => abort("expected App expr")
      }
    _ => abort("expected Check")
  }
}

///|
test "definition test simple definition" {
  match test_parse_command("Definition id : A -> A := fun x => x.") {
    Definition(name, paramGroups, _, _, _, _, _, _) => {
      assert_true(name.lexeme() == "id")
      assert_true(paramGroups.length() == 0)
    }
    _ => abort("expected Definition")
  }
}

///|
test "definition test keywords" {
  let keywords = [
    "Definition", "Theorem", "Lemma", "Conjecture", "Corollary", "Hypothesis", "Proposition",
  ]
  for kw in keywords {
    let cmd = test_parse_command("\{kw} foo (x : A) : A := x.")
    match cmd {
      Definition(_, _, _, _, _, _, _, _) => ()
      _ => abort("expected Definition for \{kw}")
    }
  }
}

///|
test "definition test with multiple param groups" {
  match test_parse_command("Definition f (x : A) {y : B} (z : C) : D := x.") {
    Definition(_, paramGroups, _, _, _, _, _, _) =>
      assert_true(paramGroups.length() == 3)
    _ => abort("expected Definition")
  }
}

///|
test "definition test param type mode is scoped" {
  let ty = "(fun y => y) Type"
  let cmd = test_parse_command(
    "Definition k (x : \{ty}) {fun : \{ty}} : Type := x.",
  )
  let expected = test_parse_expr(ty)
  match cmd {
    Definition(_, paramGroups, _, _, _, _, _, _) => {
      let explicit = paramGroups[0]
      let expectedPrinted = expected.to_string()
      assert_true(explicit.type_ann().unwrap().to_string() == expectedPrinted)

      let implicitGroup = paramGroups[1]
      let firstName = implicitGroup.names()[0]
      assert_true(firstName.kind() == Kind::Ident)
      assert_true(firstName.lexeme() == "fun")
      assert_true(
        implicitGroup.type_ann().unwrap().to_string() == expectedPrinted,
      )
    }
    _ => abort("expected Definition")
  }
}

///|
test "notation test left assoc notation" {
  match test_parse_command("Notation left 50 (+) := add.") {
    Notation(name, assoc, prec, _, _, _, _, _, _, _) => {
      assert_true(name.lexeme() == "+")
      assert_true(assoc == Assoc::Left)
      assert_true(prec == 50)
    }
    _ => abort("expected Notation")
  }
}

///|
test "notation test right assoc notation" {
  match test_parse_command("Notation right 60 (^) := pow.") {
    Notation(name, assoc, prec, _, _, _, _, _, _, _) => {
      assert_true(name.lexeme() == "^")
      assert_true(assoc == Assoc::Right)
      assert_true(prec == 60)
    }
    _ => abort("expected Notation")
  }
}

///|
test "macro test without params" {
  match test_parse_command("Macro id := fun x => x.") {
    Macro(name, params, _, _, lparen, rparen, _, _) => {
      assert_true(name.lexeme() == "id")
      assert_true(params.is_empty())
      assert_true(lparen.is_empty())
      assert_true(rparen.is_empty())
    }
    _ => abort("expected Macro")
  }
}

///|
test "macro test with params" {
  match test_parse_command("Macro apply (f x) := f x.") {
    Macro(name, params, _, _, lparen, rparen, _, _) => {
      assert_true(name.lexeme() == "apply")
      assert_true(params.length() == 2)
      assert_true(lparen.is_some())
      assert_true(rparen.is_some())
    }
    _ => abort("expected Macro")
  }
}

///|
test "program test parse program" {
  let prog = test_parse_program(
    "Axiom Nat : Type. Definition id (A : Type) (x : A) : A := x. Macro m (x) := id Nat x. Check m 0.",
  )
  assert_true(prog.commands().length() == 4)
  assert_true(prog.loc().valid())
}

///|
test "error test unexpected token" {
  assert_true(fails_to_parse_command(":= x"))
}

///|
test "error test missing dot" {
  assert_true(fails_to_parse_command("Axiom x : A"))
}

///|
test "error test missing colon" {
  assert_true(fails_to_parse_command("Axiom x A."))
}

///|
test "error test unmatched paren" {
  assert_true(fails_to_parse_expr("(x"))
}

///|
test "error test empty paren" {
  assert_true(fails_to_parse_expr("()"))
}

///|
test "error test invalid assoc" {
  assert_true(fails_to_parse_command("Notation invalid 50 (+) := add."))
}

///|
test "error test duplicate param name" {
  assert_true(fails_to_parse_command("Definition f (x : A) (x : B) : C := x."))
}

///|
fn test_parse_expr_with_ops(
  input : String,
  ops : Array[Operator],
) -> Expr raise Error {
  let ctx = parse_context(input, "<test>", Map::new())
  for op in ops {
    ctx.infix_ops()[op.lexeme] = op
  }
  let (expr, _) = parse_expr(ctx)
  expr
}

///|
fn op_plus() -> Operator {
  { lexeme: "+", prec: 50, assoc: Left, }
}

///|
fn op_times() -> Operator {
  { lexeme: "*", prec: 60, assoc: Left, }
}

///|
fn op_arrow() -> Operator {
  { lexeme: "~>", prec: 50, assoc: Right, }
}

///|
test "infix test simple infix operator" {
  let expr = test_parse_expr_with_ops("a + b", [op_plus()])
  match expr {
    App(_, _, infix) => assert_true(infix)
    _ => abort("expected App")
  }
}

///|
test "infix test left associativity" {
  let expr = test_parse_expr_with_ops("a + b + c", [op_plus()])
  match expr {
    App(_, args, infix) => {
      assert_true(infix)
      match args[0] {
        Explicit(e) =>
          match e {
            App(_, _, _) => ()
            _ => abort("expected nested App")
          }
        _ => abort("expected Explicit")
      }
    }
    _ => abort("expected App")
  }
}

///|
test "infix test right associativity" {
  let expr = test_parse_expr_with_ops("a ~> b ~> c", [op_arrow()])
  match expr {
    App(_, args, infix) => {
      assert_true(infix)
      match args[1] {
        Explicit(e) =>
          match e {
            App(_, _, _) => ()
            _ => abort("expected nested App")
          }
        _ => abort("expected Explicit")
      }
    }
    _ => abort("expected App")
  }
}

///|
test "infix test precedence" {
  let expr = test_parse_expr_with_ops("a + b * c", [op_plus(), op_times()])
  match expr {
    App(func, args, _) => {
      match func {
        Var(name) => assert_true(name.lexeme() == "+")
        _ => abort("expected Var func")
      }
      match args[1] {
        Explicit(e) =>
          match e {
            App(innerFunc, _, _) =>
              match innerFunc {
                Var(name) => assert_true(name.lexeme() == "*")
                _ => abort("expected Var inner func")
              }
            _ => abort("expected nested App")
          }
        _ => abort("expected Explicit")
      }
    }
    _ => abort("expected App")
  }
}

///|
test "infix test in fun body" {
  let expr = test_parse_expr_with_ops("fun x y => x + y", [op_plus()])
  match expr {
    Fun(_, body, _, _) =>
      match body {
        App(_, _, _) => ()
        _ => abort("expected App body")
      }
    _ => abort("expected Fun")
  }
}
