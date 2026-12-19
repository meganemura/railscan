# frozen_string_literal: true
require "sigfactory"
require_relative "relation_context"

root, *files = ARGV
raise if files.empty?
index = RelationContext.index(root)
project = Sigfactory::Project.new(File.expand_path(root))
project.call_files(files)
builder = project.send(:alias_builder)
files.each do |path|
  file = File.join(root,path)
  tree = Prism.parse_file(file)
  raise path unless tree.success?
  tree.value.statements.body.select { |n| Prism::ClassNode === n || Prism::ModuleNode === n }.each do |cls|
    next unless Prism::StatementsNode === cls.body
    owner = "::" + cls.constant_path.slice.delete_prefix("::")
    defs = cls.body.body.grep(Prism::DefNode)
    defs.reject(&:receiver).each do |fn|
      site = FinderShape.candidate(fn) or next
      row = FinderShape.summary(builder,site,index)
      next unless row
      puts JSON.generate(path:,sha:Digest::SHA256.file(file).hexdigest,owner:,name:fn.name,line:fn.location.start_line,
        scope:"lexical owner only, runtime receiver coverage not established",observation:row)
    end
  end
end
