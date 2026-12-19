# frozen_string_literal: true
require_relative "inventory"

module OwnerKinds
  module_function
  def collect(node,owner,path,defs)
    case node
    when Prism::ConstantWriteNode
      v = node.value
      if Prism::CallNode === v && v.receiver&.slice == "Data" && v.name == :define
        defs["#{owner}::#{node.name}"] << ["class",path,node.location.start_line]
      end
    when Prism::ClassNode,Prism::ModuleNode
      raw = node.constant_path.slice
      owner = raw.start_with?("::") ? raw : "#{owner}::#{raw}"
      defs[owner] << [Prism::ClassNode === node ? "class" : "module",path,node.location.start_line]
    end
    node.compact_child_nodes.each { collect(_1,owner,path,defs) }
  end

  def check(root,text,repair:false)
    defs = Hash.new { |h,k| h[k] = [] }
    Dir.glob("app/**/*.rb",base:root).sort.each do |path|
      ast = Prism.parse_file("#{root}/#{path}")
      raise path unless ast.success?
      collect(ast.value,"",path,defs)
    end
    lines = text.lines
    evidence = []
    RBS::Parser.parse_signature(text).last.each do |d|
      next if RBS::AST::Declarations::Interface === d
      name = d.name.to_s
      expected = defs[name].map(&:first).uniq
      raise [name,expected].inspect unless expected.one?
      actual = case d
      when RBS::AST::Declarations::Module then "module"
      when RBS::AST::Declarations::Class then "class"
      else raise name
      end
      i = d.location.start_line-1
      if actual != expected.first
        raise "owner kind #{name}" unless repair && lines[i].chomp == "#{actual} #{name}"
        lines[i] = "#{expected.first} #{name}\n"
      end
      evidence << {owner:name,locations:defs[name],line:i+1,before:actual,after:expected.first}
    end
    [lines.join,evidence]
  end
end
