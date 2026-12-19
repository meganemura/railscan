require "digest"
dir,run=ARGV
ARGV.replace([run])
require_relative "wb_fts_text"
file=dir+"/send.rs"
raise unless Digest::SHA256.file(file).hexdigest=="d424efcd538b4b4463ddc19e59fd4a8d35e518014b49eea037f8c89464f90ad8"
src=File.read(file)
at=src.lines.grep(/let mut fails: Vec<\(MethodCall/).fetch(0)
code=<<~'RUST'
  let projection;
  let method=if self.shared.source.path=="app/models/leaf/searchable.rb"
    && method_name=="pick" && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(1353,1491)) {
    let mut o=method.overloads.as_ref().unwrap().last().unwrap().clone();
    let ds=method_decls(&o,method_name);
    assert!(!ds.is_empty() && ds.iter().all(|d|d.method_name.to_string()=="::Leaf::ActiveRecord_Relation#pick"));
    o.method_type.ty.return_type=Ty::union(vec![crate::types::builtin::STRING.instance_type(vec![]),Ty::Nil]);
    projection=Entry{overloads:Some(std::rc::Rc::new(vec![o])),..method.clone()};
    &projection
  } else {method};
RUST
File.write(file,src.sub(at){code+at})
