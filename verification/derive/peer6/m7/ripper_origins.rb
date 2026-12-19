require "ripper"
require "digest"
require "json"

# Only direct instance definitions in explicit module/class bodies.
def constant(n)
  case n.first
  when :const_ref, :var_ref then n.fetch(1).fetch(1)
  when :const_path_ref then constant(n[1])+"::"+n[2][1]
  else raise n.first.to_s
  end
end

def declarations(stmts,owner,defs)
  stmts.each do |n|
    case n.first
    when :module,:class
      body=n.last
      raise unless body.first==:bodystmt
      declarations(body[1],[owner,constant(n[1])].compact.join("::"),defs)
    when :def
      _,name,(line,_) = n[1]
      raise if defs.key?([owner,name])
      defs[[owner,name]]=[name,line,nil]
    when :command
      next unless n[1][1]=="alias_method"
      name,source=n[2][1].map do |arg|
        raise unless arg.first==:symbol_literal && arg[1].first==:symbol
        arg[1][1][1]
      end
      raise if defs.key?([owner,name])
      orig,line,_=defs.fetch([owner,source])
      defs[[owner,name]]=[orig,line,n[1][2][0]]
    end
  end
end

app,rails,out=ARGV
paths=Dir.glob("app/helpers/**/*.rb",base:app).sort+
  ["lib/rails_ext/action_text_tag_helper.rb","actiontext/app/helpers/action_text/tag_helper.rb"]
rows=[]
paths.each do |path|
  code=File.read(File.join(path.start_with?("actiontext/") ? rails : app,path))
  digest=Digest::SHA256.hexdigest(code)
  defs={}
  tree=Ripper.sexp(code) or raise path
  declarations(tree.fetch(1),nil,defs)
  defs.each do |(owner,name),(original,line,aliasLine)|
    rows<<{path:,aliasLine:,origin:{owner:,name:,original:,line:,digest:}}
  end
end
File.write(out,JSON.generate(rows))
p [paths.size,rows.size]
