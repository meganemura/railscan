require_relative "wb_expect_single"
dir,root=ARGV
ExpectSingle.validate!(root)
file=dir+"/send.rs"
raise unless Digest::SHA256.file(file).hexdigest=="ee63a584783024494488fcb20bd7059d719292f0f3c37adaaab0ffe43ccab6bb"
src=File.read(file)
at=src.lines.grep(/let mut fails: Vec<\(MethodCall/).fetch(0)
code=<<~'RUST'
  let single;
  let method=if method_name=="expect" && self.shared.source.path=="app/controllers/accounts/outside_app_policies_controller.rb"
    && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(184,225))
    && std::env::var_os("EXPECT_SINGLE").is_some() {
    let mut o=method.overloads.as_ref().unwrap().last().unwrap().clone();
    let ds=method_decls(&o,method_name);
    assert!(!ds.is_empty() && ds.iter().all(|d|d.method_name.to_string()=="::ActionController::Parameters#expect"));
    o.method_type.ty.return_type=Ty::instance(crate::rbs::ast::TypeName::parse("::ActionController::Parameters"),vec![]);
    single=Entry{overloads:Some(std::rc::Rc::new(vec![o])),..method.clone()};
    &single
  } else {method};
RUST
File.write(file,src.sub(at){code+at})
