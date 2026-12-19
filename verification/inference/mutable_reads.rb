# frozen_string_literal: true
require_relative "context_graph"
app,src,attrs,out = ARGV
raise if File.exist?(out)
reports = %w[scarp steep].map { JSON.parse(File.read("#{src}/#{_1}.json")).last }
raise unless reports.all? { _1["entries"].empty? }
indices = reports.map { _1["calls"].group_by(&:first) }
def target(indices,r,expr)
  loc = expr.location
  key = [r[:path],{"line"=>loc.start_line,"column"=>loc.start_character_column},
    {"line"=>loc.end_line,"column"=>loc.end_character_column},expr.name.to_s]
  answers = indices.map do |index|
    hits = index[key]
    hits.first.last if hits&.one? && hits.first[1] == "typed"
  end.uniq
  answers.first.first if answers.size == 1 && answers.first&.size == 1 && answers.first.first
end
models = JSON.parse(File.read("#{app}/.sigfactory/facts.json"))["models"].to_h { [_1["name"],_1] }
facts = JSON.parse(File.read(attrs))
rows = Inventory.measure(app,"#{src}/sig")
sigs = Inventory.index("#{src}/sig")
known = {}
changes = []
pending = {}
FileUtils.cp_r(src,out)
loop do
  count = changes.size
  rows.each do |r|
    owner,kind,name = r[:key]
    id = "#{owner}##{name}"
    next if kind != :instance || known.key?(id) || !r[:decl] || !r[:params].empty?
    next unless reports.all? { _1["sources"][r[:path]] == r[:sha] }
    expr = single(r)
    next unless expr && !expr.block
    proof = {}
    dispatch = target(indices,r,expr)
    result = nil
    if Prism::InstanceVariableReadNode === expr.receiver && !expr.arguments
      matches = facts.select { "::#{_1['model']}##{_1['column']}" == dispatch }
      next unless matches.one?
      fact = matches.first
      value = "::#{fact.fetch('reads')}"
      next unless fact["cast_results"]&.sort == [value,"nil"].sort && r[:decl].end_with?("-> #{value}")
      next unless Digest::SHA256.file("#{app}/#{fact.fetch('cast_file')}").hexdigest == fact.fetch("cast_sha")
      next unless Digest::SHA256.file("#{app}/#{fact.fetch('path')}").hexdigest == fact.fetch("sha")
      next unless models.fetch(fact["model"])["attributes"].any? { _1["name"] == fact["column"] && _1["type"] == fact["adapter"] }
      proof = {rule:"mutable reader",fact:,dispatch:,ivar:expr.receiver.name}
      result = "#{value}?"
    elsif r[:decl].end_with?("-> untyped")
      if expr.name == :pluck
        result = projection(expr,[],[],models,facts,proof,app)
        proof[:rule] = "fresh database projection"
        # Both checkers need the correlated pluck overload before the
        # signature can be installed. Keep the derivation separately.
        pending[id] = {proof:,result:,reason:"missing tuple overload"} if result
        next unless ENV["TRY_TUPLES"] == "1"
      elsif !expr.arguments && !expr.safe_navigation? && known[dispatch]
        recv = expr.receiver
        if recv
          next unless Prism::CallNode === recv && recv.name == :new && !recv.block && !recv.safe_navigation?
          ctor = target(indices,r,recv)
          next unless ctor == "#{dispatch.split('#').first}.new"
          proof[:constructor] = ctor
        end
        proof.merge!(rule:"normal forwarding",dep:dispatch)
        result = known[dispatch]
      elsif expr.safe_navigation? && !expr.arguments && Prism::CallNode === expr.receiver
        recv = expr.receiver
        next if recv.receiver || recv.arguments || recv.block
        dep = target(indices,r,recv)
        t = known[dep]
        next unless t&.match?(/\A::[\w:]+\?\z/)
        decls = sigs[[t.delete_suffix("?"),:instance,expr.name]]
        next unless decls.one?
        file,method = decls.first
        text = method.location.source
        match = text.match(/\Adef \w+: \(\)(?: \?\{ \(\?\) -> untyped \})? -> (::[\w:]+)\z/)
        next unless match
        result = "#{match[1]}?"
        proof = {rule:"nil bypass",dep:,file:,text:,sha:Digest::SHA256.file("#{src}/sig/#{file}").hexdigest}
      end
    end
    next unless result
    path = "#{out}/sig/#{r[:file]}"
    text = File.read(path)
    old = r[:decl]
    replacement = old.sub(/ -> \S+\z/," -> #{result}")
    raise unless old != replacement && text.scan(old).one? && text.sub!(old,replacement)
    RBS::Parser.parse_signature(text)
    File.write(path,text)
    known[id] = result
    changes << r.slice(:site,:path,:sha).merge(id:,old:,replacement:,proof:)
  end
  break if changes.size == count
end
summary = [rows,Inventory.measure(app,"#{out}/sig")].map { Inventory.summary(_1) }
p [known,summary]
File.write("#{out}/mutable.json",JSON.pretty_generate({verified:false,changes:,pending:,summary:,
  assumes:"typed constructor and value-object contracts, stable dispatch, mutable cast outcomes, fresh DB pluck only",
  revoke:"rebuild on changes to source, declarations, schema, checker targets, adapter including casts or initialization"}))
