# frozen_string_literal: true
require_relative "memo_state"
require "prism"
require "digest"
require "json"

module TaggedMemo
  module_function
  def extract(files,host,lookup,cell,reader,tag)
    tag_cell = "@#{reader}"
    setter = "set_#{reader}"
    publications = []
    guarded = []
    writers = []
    names = [setter,reader,lookup]
    defs = []
    files.each do |path,src|
      next unless [*names,cell,tag_cell].any? { src.include?(_1) }
      t = Prism.parse(src)
      return unless t.success?
      visit = lambda do |n,parent|
        if Prism::DefNode === n && names.include?(n.name.to_s)
          defs << [path,n]
        elsif Prism::CallNode === n && n.name.to_s==setter
          return false if n.receiver || n.block || !n.arguments&.arguments&.one?
          v = n.arguments.arguments.first
          return false unless Prism::SymbolNode === v
          if v.unescaped==tag
            cond = parent.last(2).first
            return false unless path==host && Prism::IfNode === cond && cond.statements.equal?(parent.last) &&
              Prism::LocalVariableWriteNode === cond.predicate && cond.predicate.value.slice==lookup &&
              Prism::CallNode === cond.predicate.value
            publications << [path,cond.predicate.location.start_offset,n.location.start_offset]
          end
        elsif Prism::AndNode === n && n.left.slice=="#{reader}.#{tag}?" &&
            Prism::CallNode === n.right && n.right.receiver&.slice==lookup && Prism::CallNode === n.right.receiver
          guarded << [path,n.left.location.start_offset,n.right.location.start_offset,n.right.name]
        elsif n.respond_to?(:name) && [cell,tag_cell].include?(n.name.to_s) &&
            n.type.to_s.start_with?("instance_variable") && !n.is_a?(Prism::InstanceVariableReadNode)
          writers << [path,n]
        elsif Prism::SymbolNode === n && [cell,tag_cell,setter].include?(n.unescaped)
          return false
        end
        n.compact_child_nodes.all? { visit.call(_1,parent+[n]) }
      end
      return unless visit.call(t.value,[])
    end
    return if publications.empty? || guarded.empty? || writers.size!=3
    return unless defs.map { _1.last.name.to_s }.sort==names.sort
    f = defs.to_h { |path,n| [n.name.to_s,n] }
    arg = f[setter].parameters&.requireds&.first&.name or return
    return unless f[setter].body.slice=="#{tag_cell} = #{arg}.to_s.inquiry" &&
      f[reader].body.slice=="#{tag_cell} ||= \"\".inquiry"
    a,b = f[lookup].body.body
    return unless f[lookup].body.body.size==2 && Prism::UnlessNode === a && !a.else_clause &&
      a.predicate.slice=="defined?(#{cell})" && a.statements.body.one? &&
      Prism::InstanceVariableWriteNode === a.statements.body.first &&
      a.statements.body.first.name.to_s==cell && b.slice==cell
    states = MemoState.explore(%i[read publish other reset])
    return if states.any? { |(label,value),_| label==:selected && value!=:object }
    {publications:,guarded:,writers:writers.map { |path,n| [path,n.location.start_offset,n.name] },
     paths:states.to_a,assumes:"same instance, standard StringInquirer, closed dispatch, no reflective writes, alias mutation, reentrant lookup or partial reset. Only a local conditional refinement. Retain all global diagnostics."}
  end
end

if $PROGRAM_NAME==__FILE__
  app,ledger,host,reader,tag,out = ARGV
  data = JSON.parse(File.read(ledger))
  memo = data.fetch("held_memos").fetch(0)
  files = Dir.glob("{app,test,lib,config,db}/**/*.rb",base:app).sort.to_h { |p| [p,File.read(File.join(app,p))] }
  sha = files.transform_values { Digest::SHA256.hexdigest(_1) }
  raise unless memo["sha"]==sha[memo["path"]] && data["sources"][host]==sha[host]
  proof = TaggedMemo.extract(files,host,memo["name"],memo.dig("proof","var"),reader,tag) or raise
  p proof.slice(:publications,:guarded,:writers)
  raise if File.exist?(out)
  File.write(out,JSON.generate({proof:,memo:,sha:,boot:data["boot"]}))
end
