# frozen_string_literal: true
require "sigfactory"
require_relative "joined_exit"

root, *files = ARGV
raise if files.empty?
project = Sigfactory::Project.new(File.expand_path(root))
project.call_files(files)
builder = project.send(:alias_builder)
files.each do |path|
  file = File.join(root,path)
  tree = Prism.parse_file(file)
  raise path unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
    next unless Prism::StatementsNode === cls.body
    owner = "::" + cls.constant_path.slice.delete_prefix("::")
    cls.body.body.grep(Prism::DefNode).each do |fn|
      row = JoinedExit.derive(builder,[owner],fn)
      next unless row
      puts JSON.generate(path:,sha:Digest::SHA256.file(file).hexdigest,owner:,name:fn.name,line:fn.location.start_line,
        scope:"lexical owner only, runtime receiver coverage not established",observation:row)
    end
  end
end
