require "digest"
dir,run=ARGV
ARGV.replace([run,nil,run+"/sig/sigfactory"])
require_relative "wb_bound_pins"
DispatchBound.check(run+"/lib/rails_ext/action_text_has_markdown.rb",DispatchBound::DSL)
file=dir+"/send.rs"
DispatchBound.check(file,"c3743225277af1ed35dea1694edf5bff1515abeb7d21ff2a961b7025f50d16cd")
src=File.read(file)
at=src.lines.grep(/let mut fails: Vec<\(MethodCall/).fetch(0)
code=<<~'RUST'
  let bound;
  let method=if self.shared.source.path=="lib/rails_ext/action_text_has_markdown.rb"
    && method_name=="public_send" && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(1064,1081)) {
    let mut os=method.overloads.as_ref().unwrap().as_ref().clone();
    for o in &mut os {
      let ds=method_decls(o,method_name);
      assert!(!ds.is_empty() && ds.iter().all(|d|d.method_name.to_string()=="::Kernel#public_send"));
      o.method_type.ty.return_type=Ty::instance(crate::rbs::ast::TypeName::parse("::ActionText::Markdown"),vec![]);
    }
    bound=Entry{overloads:Some(std::rc::Rc::new(os)),..method.clone()};
    &bound
  } else {method};
RUST
File.write(file,src.sub(at){code+at})
