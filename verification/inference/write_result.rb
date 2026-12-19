# frozen_string_literal: true
require_relative "uniform_exit"
require_relative "exit_slice"

module WriteResult
  module_function

  def config?(n)
    Prism::CallNode === n && n.slice == "Rails.application.config"
  end

  def environment(n)
    return unless Prism::CallNode === n && Prism::ConstantReadNode === n.receiver &&
      n.receiver.name == :ENV && !n.block && !n.safe_navigation?
    args = n.arguments&.arguments
    return unless args && Prism::StringNode === args.first
    case n.name
    when :[] then %w[::String nil] if args.one?
    when :fetch then ["::String"] if args.one? || (args.size == 2 && Prism::StringNode === args.last)
    end
  end

  def settings(sources)
    entries = Hash.new { |h,k| h[k] = [] }
    sources.each do |path,src|
      next unless src.include?("config")
      tree = Prism.parse(src)
      raise path unless tree.success?
      top = tree.value.statements.body
      queue = top.dup
      queue.each do |n|
        queue.concat(n.compact_child_nodes)
        next unless n.respond_to?(:receiver) && config?(n.receiver)
        if n.respond_to?(:write_name)
          entries[n.write_name.to_s.delete_suffix("=")] << {types:nil}
          next
        end
        return {} unless Prism::CallNode === n
        return {} if %i[send public_send __send__ []=].include?(n.name)
        next unless n.attribute_write?
        key = n.name.to_s.delete_suffix("=")
        types = environment(n.arguments.arguments.last) if top.include?(n) && path.start_with?("config/initializers/")
        entries[key] << {path:,line:n.location.start_line,sha:Digest::SHA256.hexdigest(src),types:}
      end
    end
    entries.filter_map { |k,v| [k,v.first] if v.one? && v.first[:types] }.to_h
  end

  def derive(fn,settings)
    paths = UniformExit.paths(fn) or return
    return if paths.empty?
    proof = paths.map do |n|
      return unless Prism::CallNode === n && n.attribute_write? && !n.safe_navigation? && !n.block
      rhs = n.arguments.arguments.last
      types = environment(rhs)
      if (lit = ExitSlice.literal(rhs))
        types = [lit]
      elsif Prism::CallNode === rhs && config?(rhs.receiver) && !rhs.arguments && !rhs.block
        origin = settings[rhs.name.to_s] or return
        types = origin.fetch(:types)
      end
      return unless types
      {writer:n.name,line:n.location.start_line,rhs:rhs.location.start_offset,origin:,types:}
    end
    union = proof.flat_map { _1.fetch(:types) }.uniq.sort
    {status: :conditional,result:union.one? ? union.first : "(#{union.join(' | ')})",proof:,
     source:Digest::SHA256.hexdigest(fn.slice),
     assumes:"normal setter expression evaluates to its RHS, standard ENV, unique completed initializer and stable configuration, no external or indirect settings writes"}
  end
end

if $PROGRAM_NAME == __FILE__
  root,ledger = ARGV
  files = JSON.parse(File.read(ledger)).fetch("sources").filter_map do |path,sha|
    next unless path.end_with?(".rb")
    source = File.read(File.join(root,path))
    raise path unless Digest::SHA256.hexdigest(source) == sha
    [path,source]
  end.to_h
  settings = WriteResult.settings(files)
  files.each do |path,src|
    next unless path.start_with?("app/controllers/")
    Prism.parse(src).value.statements.body.each do |cls|
      next unless (Prism::ModuleNode === cls || Prism::ClassNode === cls) && Prism::StatementsNode === cls.body
      owner = "::" + cls.constant_path.slice.delete_prefix("::")
      cls.body.body.grep(Prism::DefNode).each do |fn|
        row = WriteResult.derive(fn,settings) or next
        puts JSON.generate(path:,sha:Digest::SHA256.hexdigest(src),owner:,name:fn.name,observation:row)
      end
    end
  end
end
