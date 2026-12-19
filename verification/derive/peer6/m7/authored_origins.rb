require "ripper"
require "digest"
require "json"

def constant_path(n)
  case n.first
  when :const_ref,:var_ref then n[1][1]
  when :top_const_ref then "::"+n[1][1]
  when :const_path_ref then constant_path(n[1])+"::"+n[2][1]
  else raise n.first.to_s
  end
end

def macro(call,owner,path,out)
  _,(_,name,(line,_)),actual=call
  return unless %w[attr_reader attr_accessor mattr_accessor cattr_accessor has_markdown].include?(name)
  raise path unless actual.first==:args_add_block && actual.last==false
  fields=actual[1].take_while{|x|x.first==:symbol_literal}.map{|x|x[1][1][1]}
  raise name if fields.empty?
  fields.each{|field|out<<[owner,name,field,path,line]}
end

def scan(nodes,owner,side,path,defs,macros)
  nodes.each do |x|
    case x[0]
    when :class,:module
      part=constant_path(x[1])
      o=part.start_with?("::") ? part : owner+"::"+part
      scan(x.last[1],o,false,path,defs,macros)
    when :sclass
      scan(x[2][1],owner,true,path,defs,macros) if x[1].dig(1,1)=="self"
    when :def,:defs
      next if x[0]==:defs && x[1].dig(1,1)!="self"
      _,name,(line,_)=x[x[0]==:def ? 1 : 3]
      defs[[owner,(side || x[0]==:defs).to_s,name]] << [path,line]
    when :method_add_block
      call=x[1]
      if call.first==:method_add_arg && call[1].first==:fcall && call[1][1][1]=="class_methods"
        scan(x[2].last[1],owner+"::ClassMethods",false,path,defs,macros)
      elsif call.first==:command && !side
        macro(call,owner,path,macros)
      end
    when :command
      macro(x,owner,path,macros) unless side
    end
  end
end

app,inventory,cert,out=ARGV
raise unless Digest::SHA256.file(inventory).hexdigest=="9aca1dbbf1566541806430a91ba608420a99fc470a77b125677d005e3cb60831"
raise unless Digest::SHA256.file(cert).hexdigest=="fad055185d94de0249c3fe18a221c7544e4aea6b71418c5dd0489bce6b12f13a"
j=JSON.load_file(inventory)
keys=j.fetch("keys")
raise unless JSON.load_file(cert).all?{|rows|rows.map{|e|JSON.parse(e["key"])}==keys}
defs=Hash.new{|h,k|h[k]=[]}
macros=[]
files=Dir.glob("{app,lib,test}/**/*.rb",base:app).sort
raise unless files==j.fetch("files").keys.sort
files.each do |path|
  raw=File.read("#{app}/#{path}")
  raise path unless Digest::SHA256.hexdigest(raw)==j["files"][path]
  sexp=Ripper.sexp(raw) or raise path
  scan(sexp.last,"",false,path,defs,macros)
end
rows=keys.each_with_index.map do |k,i|
  direct=defs[k.drop(1)]
  prism=j["definitions"].fetch(i.to_s,[])
  p [k,direct,prism] unless direct==prism
  {key:k,prism:,direct:}
end
p [rows.size,rows.count{|r|r[:direct].one?},macros.size]
File.write(out,JSON.generate({rows:,macros:,files:j["files"]}))
