require "prism"
require "digest"
require "json"

module Callback
  module_function

  def local(n)
    n.name if Prism::LocalVariableReadNode === n
  end

  # Location evidence only. Neither the name << nor method(:<<) implies
  # ordinary Array dispatch. Binding and entry closure are separate premises.
  def extract(n)
    if Prism::LambdaNode === n
      ps = n.parameters
      return unless Prism::BlockParametersNode === ps && ps.locals.empty? && ps.parameters
      args = ps.parameters.compact_child_nodes
      return unless args.size == 1 && Prism::RequiredParameterNode === args.first
      return unless Prism::StatementsNode === n.body && n.body.body.size == 1
      call = n.body.body.first
      return unless Prism::CallNode === call && call.name == :<< && !call.block && !call.safe_navigation?
      rhs = call.arguments&.arguments
      return unless rhs&.size == 1 && local(rhs.first) == args.first.name
      name = local(call.receiver)
      return unless name && name != args.first.name && call.receiver.depth == 1
      kind = :cell
    elsif Prism::CallNode === n && n.name == :method && !n.block && !n.safe_navigation?
      args = n.arguments&.arguments
      return unless args&.size == 1 && Prism::SymbolNode === args.first && args.first.unescaped == "<<"
      name = n.receiver ? local(n.receiver) : :self
      return unless name
      kind = :bound
    else
      return
    end
    [kind,name,n.location.start_offset,n.location.end_offset]
  end

end

module Callback
  module_function
  def scan(path)
    src = File.binread(path)
    parsed = Prism.parse(src)
    return {gap: :parse, path:} unless parsed.success?
    nodes = [parsed.value]
    sites = []
    candidates = 0
    nodes.each do |n|
      nodes.concat(n.compact_child_nodes)
      next unless Prism::LambdaNode === n || (Prism::CallNode === n && n.name == :method)
      candidates += 1
      shape = extract(n)
      next unless shape
      sites << {shape:,line:n.location.start_line, result: :receiver_if_builtin,
        gap: :unverified_dispatch_and_lifetime}
    end
    {path:,sha:Digest::SHA256.hexdigest(src),candidates:,sites:}
  rescue SystemCallError,ArgumentError => e
    {gap:e.class.name,path:}
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply source directories" if ARGV.empty?
  ARGV.each do |root|
    files = Dir.glob("#{root}/**/*.rb",File::FNM_DOTMATCH).sort
    abort "empty root #{root}" if files.empty?
    summary = {files:files.size, gaps:0, candidates:0, sites:0}
    files.each do |path|
      row = Callback.scan(path)
      summary[:gaps] += 1 if row[:gap]
      summary[:candidates] += row.fetch(:candidates,0)
      summary[:sites] += row.fetch(:sites,[]).size
      puts JSON.generate(row.merge(root:root))
    end
    warn JSON.generate(summary.merge(root:root))
  end
end
