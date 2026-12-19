# frozen_string_literal: true
require_relative "short_exits"

# Inventory only: containment is a possible use, not proof of a typed result.
module DependencySites
  module_function

  def inspect_site(node,parents)
    uses = []
    while (parent = parents[node])
      case parent
      when Prism::DefNode
        return {method:parent.name,line:parent.location.start_line,uses:}
      when Prism::CallNode
        uses << {call:parent.name,role:parent.receiver == node ? :receiver : parent.block == node ? :block : :argument}
      when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode
        uses << {write:parent.name}
      when Prism::ReturnNode,Prism::AndNode,Prism::OrNode,Prism::BlockNode,Prism::IfNode,Prism::UnlessNode
        uses << {branch:parent.type}
      end
      node = parent
    end
    {method:nil,uses:}
  end

  def collect(root,files,indexes)
    rows = []
    files.each do |path,sha|
      next unless path.start_with?("app/") && path.end_with?(".rb")
      file = File.join(root,path)
      raise path unless Digest::SHA256.file(file).hexdigest == sha
      tree = Prism.parse_file(file)
      raise path unless tree.success?
      nodes = [tree.value]
      parents = {}
      nodes.each do |n|
        n.compact_child_nodes.each { |c| parents[c] = n; nodes << c }
      end
      nodes.grep(Prism::CallNode).each do |call|
        hit = ShortExits.witness(call,path,indexes)
        next unless hit && hit[:call]["return_type"] == "untyped"
        rows << {path:,sha:,hit:,**inspect_site(call,parents)}
      end
    end
    rows
  end
end

if $PROGRAM_NAME == __FILE__
  root,boot,out,*paths = ARGV
  raise unless paths.size == 2
  reports = paths.map { Digest::SHA256.file(_1).hexdigest }
  counts = paths.map { |p| JSON.parse(File.read(p))["files"].select { _1["kind"]=="ruby" }.sum { |f| f["calls"].size } }
  rows = DependencySites.collect(root,JSON.parse(File.read(boot)).fetch("inputs").fetch("files"),paths.map { ShortExits.index(_1) })
  File.write(out,JSON.pretty_generate({boot:Digest::SHA256.file(boot).hexdigest,reports:,counts:,rows:}))
  p [counts,rows.size]
  rows.group_by { _1[:hit][:call]["method_decls"] }.sort_by { |_,rs| -rs.size }.first(12).each do |decl,rs|
    p [decl,rs.size,rs.filter_map { |r| [r[:path],r[:line]] if r[:method] }.uniq.size]
  end
end
