# Census only. Literal syntax constrains the VM class, never the method table.
require_relative "window"
require_relative "value"
require_relative "skip"
require "prism"
require "zlib"
require "rubygems/package"

def sources
  if ARGV.empty?
    IO.popen(%w[git ls-files test/fixture/shop/app], &:readlines).each do |line|
      path = line.chomp
      yield path, File.binread(path) if path.end_with?(".rb")
    end
  else
    ARGV.sort.each do |gem|
      File.open(gem, "rb") do |io|
        tar = Gem::Package::TarReader.new(io)
        tar.each do |data|
          next unless data.full_name == "data.tar.gz"
          Zlib::GzipReader.wrap(data) do |gz|
            Gem::Package::TarReader.new(gz) do |files|
              files.each do |f|
                yield "#{gem}/#{f.full_name}", f.read if f.file? && f.full_name.match?(%r{\Alib/.*\.rb\z})
              end
            end
          end
        end
      end
    end
  end
end

counts = Hash.new(0)
windows = Hash.new(0)
sources do |path, src|
  counts[:files] += 1
  parsed = Prism.parse(src.force_encoding("UTF-8"))
  unless parsed.success?
    counts[:parse_errors] += 1
    next
  end
  dead = {}
  probes = {}
  queue = [parsed.value]
  queue.each do |node|
    queue.concat(node.compact_child_nodes)
    probes[node.value.object_id] = true if Prism::DefinedNode === node
    Skip.children(node).each { |child| dead[child.object_id] = true }
    next unless Prism::CallNode === node
    counts[:calls] += 1
    if probes[node.object_id]
      counts[:defined_probe] += 1
      puts [path, node.location.start_offset, node.name].inspect
      next
    end
    r = node.receiver
    if dead[node.object_id] || (node.safe_navigation? && Prism::NilNode === r)
      counts[:skipped] += 1
      puts [path, node.location.start_offset, node.name].inspect
    elsif [Prism::ArrayNode, Prism::HashNode, Prism::IntegerNode, Prism::StringNode,
           Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::TrueNode,
           Prism::FalseNode, Prism::NilNode].any? { |k| k === r }
      counts[r.type] += 1
      windows[Window.reason(node)] += 1
    else
      if (kinds = Value.classes(r))
        counts[kinds.one? ? :extra_single : :extra_union] += 1
        windows[Window.reason(node)] += 1
        next
      end
      counts[:unknown_origin] += 1
    end
  end
end
p counts
p windows
