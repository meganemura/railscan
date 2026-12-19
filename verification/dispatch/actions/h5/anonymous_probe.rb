# Standalone sensitivity experiment, not a source rewrite or adoption rule.
require "sigfactory"
require "sigfactory/project"
require "json"
module AnonymousProbe
  NAME=:__rd4_anonymous_keywords
  SEEN=[]
  def parse_with_comments(buffer)
    tree, comments=super
    return [tree,comments] unless buffer.source.include?("**")
    raise if buffer.source.include?(NAME.to_s)
    [lower(tree,false),comments]
  end
  def lower(node,active)
    return node unless Parser::AST::Node===node
    if node.type==:def
      active=node.children[1].children.any?{|arg|arg.type==:kwrestarg && arg.children.compact.empty?}
    elsif active && %i[defs block numblock itblock class module sclass].include?(node.type)
      return node
    elsif active && node.type==:kwrestarg
      return node.updated(nil,[NAME])
    elsif active && node.type==:forwarded_kwrestarg
      loc=node.location.expression
      SEEN<<[loc.source_buffer.name,loc.line,loc.column]
      return node.updated(:kwsplat,[node.updated(:lvar,[NAME])])
    end
    children=node.children.map{|child|lower(child,active)}
    children==node.children ? node : node.updated(nil,children)
  end
end
root,out=ARGV
paths=%w[arrangement books leaves].map{|name|"app/helpers/#{name}_helper.rb"}
Steep::Source.new_parser.class.prepend(AnonymousProbe) if ENV["LOWER"]=="1"
project=Sigfactory::Project.new(File.expand_path(root))
rows=project.results(paths).map(&:to_h)
p [rows.size,rows.count{|r|r[:body]!="untyped"},project.failed.keys,AnonymousProbe::SEEN.uniq.size]
File.write(out,JSON.generate({seen:AnonymousProbe::SEEN.uniq,failed:project.failed,rows:,verified:false}))
