# frozen_string_literal: true
require "sigfactory"
require_relative "tail_contract"

root, *files = ARGV
raise if files.empty?
project = Sigfactory::Project.new(File.expand_path(root))
project.call_files(files)
builder = project.send(:alias_builder)
files.each do |path|
  tree = Prism.parse_file(File.join(root,path))
  raise path unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
    next unless Prism::StatementsNode === cls.body
    owner = "::" + cls.constant_path.slice.delete_prefix("::")
    cls.body.body.grep(Prism::DefNode).each do |fn|
      next if fn.receiver
      _,tail = ExitSlice.exits(fn.body)
      next unless Prism::CallNode === tail && Prism::CallNode === tail.receiver
      next if tail.receiver.receiver
      begin
        receivers = FormatProof.read(builder,owner,tail.receiver.name).map { _1[:result].delete_suffix("?") }.uniq
        row = TailContract.check(builder,fn,[owner],receivers)
      rescue StandardError => e
        row = {status: :unread, reason:e.class.name}
      end
      puts JSON.generate(path:,owner:,name:fn.name,line:fn.location.start_line,
        scope:"lexical candidates only, runtime coverage unverified",observation:row)
    end
  end
end
