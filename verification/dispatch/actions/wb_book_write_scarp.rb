dir,root=ARGV
ARGV.replace([root])
require_relative "wb_book_write"
sig=root+"/sig/sigfactory/book.rbs"
raise unless File.readlines(sig).grep(/^  def update!:/).first.end_with?(" -> true?\n")
a,b=%w[synthesize send].map{|stem|dir+"/"+stem+".rs"}
raise unless Digest::SHA256.file(a).hexdigest=="b79f4dfd5d49c6f350e6b54c35fb767befe33b57dce466edac7e40ab884945a2"
raise unless Digest::SHA256.file(b).hexdigest=="0a57f425968b57dfbe95051c8b78ab996f1ce6533195456b311d292199794159"
ivar=<<~'RUST'
  "ivar" if self.shared.source.path=="app/controllers/books/publications_controller.rb"
    && sym(node,0)==Some("@book")
    && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(194,199)) =>
      self.add_typing(node,Ty::instance(crate::rbs::ast::TypeName::parse("::Book"),vec![])),
RUST
send=<<~'RUST'
  let writer;
  let method=if self.shared.source.path=="app/controllers/books/publications_controller.rb"
    && method_name=="update!" && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(194,219)) {
    let mut o=method.overloads.as_ref().unwrap().last().unwrap().clone();
    let ds=method_decls(&o,method_name);
    assert!(!ds.is_empty() && ds.iter().all(|d|d.method_name.to_string()=="::Book#update!"));
    let arg=Ty::instance(crate::rbs::ast::TypeName::parse("::ActionController::Parameters"),vec![]);
    o.method_type.ty.params=Some(crate::types::Params::build(vec![arg],vec![],None,Default::default(),Default::default(),None));
    writer=Entry{overloads:Some(std::rc::Rc::new(vec![o])),..method.clone()};
    &writer
  } else {method};
RUST
File.write(a,File.read(a).sub(/^\s*"ivar" => \{/){|s|ivar+s})
File.write(b,File.read(b).sub(/let mut fails: Vec<\(MethodCall/){|s|send+s})
