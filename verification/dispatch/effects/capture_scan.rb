# Standalone candidate inventory. No type issuance. Ruby 3.4 / Prism.
require "prism"
require "digest"
require "json"

module CaptureScan
  module_function
  OPS = %i[<< push append concat unshift prepend insert replace clear pop shift delete delete_at
    delete_if reject! select! map! collect! fill []= store merge! update].freeze
  def scan(src)
    parsed = Prism.parse(src)
    return {gap: :parse} unless parsed.success?
    work = [[parsed.value,nil]]
    sites = []
    closures = 0
    work.each do |node,context|
      if Prism::DefNode === node || Prism::ClassNode === node || Prism::ModuleNode === node ||
         Prism::SingletonClassNode === node
        context = nil
      end
      if Prism::BlockNode === node || Prism::LambdaNode === node
        closures += 1
        context = [node.type,node.location.start_offset]
      end
      node.compact_child_nodes.each { |child| work << [child,context] }
      next unless Prism::CallNode === node
      if node.name == :method && node.arguments&.arguments&.size == 1
        literal = node.arguments.arguments.first
        if Prism::SymbolNode === literal && OPS.map(&:to_s).include?(literal.unescaped)
          sites << [:bound,node.receiver&.type,literal.unescaped,node.location.start_offset,node.location.end_offset,context]
        end
      end
      next unless context && OPS.include?(node.name)
      receiver = node.receiver
      kind = case receiver
      when Prism::LocalVariableReadNode then receiver.depth > 0 ? :captured : :block_local
      when Prism::InstanceVariableReadNode then :field
      when Prism::CallNode then :indirect
      else :other
      end
      sites << [kind,receiver&.type,node.name,node.location.start_offset,node.location.end_offset,
                context,receiver.respond_to?(:name) ? receiver.name : nil]
    end
    {sha:Digest::SHA256.hexdigest(src),closures:,sites:}
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply directories" if ARGV.empty?
  ARGV.each do |dir|
    files = Dir.glob("#{dir}/**/*.rb",File::FNM_DOTMATCH).sort
    abort "no files #{dir}" if files.empty?
    counts = Hash.new(0)
    files.each do |path|
      begin
        row = CaptureScan.scan(File.binread(path))
      rescue SystemCallError, ArgumentError => e
        row = {gap:e.class.name}
      end
      counts[:gap] += 1 if row[:gap]
      counts[:closures] += row.fetch(:closures,0)
      row.fetch(:sites,[]).each { |s| counts[s.first] += 1 }
      puts JSON.generate(row.merge(path:))
    end
    warn JSON.generate(counts.merge(dir:,files:files.size))
  end
end
