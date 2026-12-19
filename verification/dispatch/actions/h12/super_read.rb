require "fileutils"
require "prism"
require "rbs"
require "digest"
require "json"
root,archive,out=ARGV
facts=File.join(archive,".sigfactory/facts.json")
models=JSON.parse(File.read(facts)).fetch("models")
rows=[]
Dir["#{root}/app/**/*.rb"].sort.each do |file|
  path=file.delete_prefix(root+"/")
  tree=Prism.parse_file(file)
  raise file unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
    next unless klass.body
    owner=klass.constant_path.slice
    klass.body.body.grep(Prism::DefNode).each do |m|
      next unless Prism::StatementsNode===m.body && m.body.body.one?
      call=m.body.body.first
      next unless Prism::CallNode===call && call.name==:html_safe && Prism::ForwardingSuperNode===call.receiver
      row={owner:,name:m.name,path:,range:[m.location.start_offset,m.location.end_offset],verified:false}
      rows<<row
      next unless call.safe_navigation? && !call.arguments && !call.block && !m.receiver && !m.parameters
      matches=models.select{|model|model["path"]==path && model["name"]==owner}
      next unless matches.one?
      attrs=matches.first.fetch("attributes").select{|a|a["name"]==m.name.to_s}
      next unless attrs.one? && attrs.first["reads"]=="::String"
      row[:attribute]=attrs.first
      row[:digest]=Digest::SHA256.file(file).hexdigest
      next unless File.identical?(file,File.join(archive,path)) || FileUtils.compare_file(file,File.join(archive,path))
      next if [owner,"html_safe","schema"].include?(ENV["HOLD"])
      sig="sig/sigfactory/#{File.basename(path,'.rb')}.rbs"
      lines=File.readlines("#{out}/#{sig}")
      raise owner unless lines.any?{|l|l.start_with?("class ::#{owner} < ")}
      ids=lines.each_index.select{|i|lines[i].match?(/^  def #{m.name}: \(\) .* -> untyped$/)}
      raise owner unless ids.one?
      # An unsaved record may still have nil even for NOT NULL.
      lines[ids.first]=lines[ids.first].sub(/ -> untyped$/," -> ::String?")
      RBS::Parser.parse_signature(lines.join)
      File.write("#{out}/#{sig}.new",lines.join)
      File.rename("#{out}/#{sig}.new","#{out}/#{sig}")
      row[:type]="::String?"
    end
  end
end
p rows.map{|r|r.values_at(:owner,:name,:type)}
File.write("#{out}/super.json",JSON.pretty_generate({rows:,facts:Digest::SHA256.file(facts).hexdigest,requires:%w[archive_schema_compatible generated_attribute_is_next no_changed_ancestor_chain no_custom_cast standard_String_html_safe SafeBuffer_subclass_of_String]}))
