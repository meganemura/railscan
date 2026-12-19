# frozen_string_literal: true
require "sigfactory"
require_relative "collector_exit"

root, *files = ARGV
raise if files.empty?
project = Sigfactory::Project.new(File.expand_path(root))
project.call_files(files)
builder = project.send(:alias_builder)
files.each do |path|
  file = File.join(root,path)
  tree = Prism.parse_file(file)
  raise path unless tree.success?
  tree.value.statements.body.grep(Prism::ModuleNode).each do |cls|
    next unless Prism::StatementsNode === cls.body
    owner = "::" + cls.constant_path.slice.delete_prefix("::")
    defs = cls.body.body.grep(Prism::DefNode)
    known = CollectorExit.solve(builder,owner,defs,allow_plain:true)
    defs.reject(&:receiver).each do |fn|
      row = known[fn.name]
      next unless row
      puts JSON.generate(path:,sha:Digest::SHA256.file(file).hexdigest,owner:,name:fn.name,line:fn.location.start_line,
        scope:"lexical owner only, runtime receiver coverage not established",observation:row)
    end
  end
end
