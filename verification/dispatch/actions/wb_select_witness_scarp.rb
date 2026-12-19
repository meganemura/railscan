require_relative "wb_select_witness"
dir,root=ARGV
raise unless SelectWitness.validate!(root,[])
file=dir+"/send.rs"
raise unless Digest::SHA256.file(file).hexdigest=="2210212b4e1a91a821249903b2ac30c0f13811d318b0cb42fe52be64a97c08b1"
src=File.read(file)
at=src.lines.grep(/let mut fails: Vec<\(MethodCall/).fetch(0)
code=<<~'RUST'
  let witness;
  let method=if method_name=="leafable" && self.shared.source.path=="app/models/leaf/editable.rb"
    && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(1210,1218))
    && std::env::var("SELECT_WITNESS").as_deref()==Ok("1")
    && std::env::var("SELECT_HOLD").unwrap_or_default().is_empty() {
    let mut o=method.overloads.as_ref().unwrap().last().unwrap().clone();
    let ds=method_decls(&o,method_name);
    assert!(!ds.is_empty() && ds.iter().all(|d|d.method_name.to_string()=="::Leaf::_Record#leafable"));
    o.method_type.ty.return_type=Ty::union(["::Page","::Section","::Picture"].iter().map(|s|
        Ty::instance(crate::rbs::ast::TypeName::parse(s),vec![])).collect::<Vec<_>>());
    witness=Entry{overloads:Some(std::rc::Rc::new(vec![o])),..method.clone()};
    &witness
  } else {method};
RUST
File.write(file,src.sub(at){code+at})
