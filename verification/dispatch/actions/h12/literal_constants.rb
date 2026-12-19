require "json"
require "digest"
require "prism"
require "rbs"
root,base,out=ARGV
held=ENV.fetch("HOLD","").split(",")
rows=[]
Dir["#{root}/app/**/*.rb","#{root}/extras/*.rb"].sort.each do |path|
  ast=Prism.parse_file(path)
  raise path unless ast.success?
  ast.value.statements.body.each do |klass|
    next unless (Prism::ModuleNode===klass || Prism::ClassNode===klass) && klass.body
    owner=klass.constant_path.slice
    next unless owner.match?(/\A[A-Z]\w*\z/)
    stem=File.basename(path,".rb")
    file="sig/sigfactory/#{stem}.rbs"
    next unless File.exist?("#{out}/#{file}")
    before="#{base}/#{stem}.rbs"
    signature=File.read(File.exist?(before) ? before : "#{out}/#{file}")
    next unless signature.lines.any?{|l|l.match?(/^(class|module) ::#{owner}(?: |$)/)}
    sig=signature.dup
    klass.body.body.grep(Prism::ConstantWriteNode).each do |n|
      old="  #{n.name}: untyped\n"
      next unless sig.lines.count(old)==1
      value=n.value
      frozen=Prism::CallNode===value && value.name==:freeze && !value.arguments && !value.block
      value=value.receiver if frozen
      type=case value
      when Prism::IntegerNode then "::Integer"
      when Prism::FloatNode then "::Float"
      when Prism::StringNode then "::String"
      when Prism::SymbolNode then "::Symbol"
      when Prism::RegularExpressionNode,Prism::InterpolatedRegularExpressionNode then "::Regexp"
      when Prism::ArrayNode
        "::Array[::String]" if frozen && !value.elements.empty? && value.elements.all?{|e|Prism::StringNode===e}
      end
      next unless type
      deps=["#{owner}::#{n.name}",owner,"stable_binding","closed_reload","literal:#{type}"]
      deps<<"ordinary_freeze" if frozen
      active=(deps&held).empty?
      rows<<{path:,sha:Digest::SHA256.file(path).hexdigest,owner:,name:n.name,line:n.location.start_line,type:,deps:,active:}
      sig.sub!(old,"  #{n.name}: #{type}\n") if active
    end
    next if sig==signature && !File.exist?(before)
    RBS::Parser.parse_signature(sig)
    File.write(before,signature) unless File.exist?(before)
    File.write("#{out}/#{file}",sig)
  end
end
p rows.map{|r|r[:type]}.tally
File.write("#{out}/literal-proof.json",JSON.pretty_generate({rows:,held:,verified:false}))
