# frozen_string_literal: true
require_relative "request_forward"

module MemberForward
  module_function
  def member(routes,source,owner,action)
    return unless %w[show update edit destroy].include?(action)
    edges = routes.select { _1["controller"]=="::"+owner && _1["action"]==action }
    return if edges.empty?
    return unless edges.all? do |r|
      next false unless !r["reason"] && r["path"]=="config/routes.rb" && r["line"]&.positive?
      line = source.lines[r["line"]-1]
      line && line.strip.match?(/\Aresources :\w+(?:, only: %i\[\s*[\w ]+\])?\z/)
    end
    edges
  end
  def infer(call)
    hit = RequestForward.direct(call)
    return unless hit && hit[:index]=="id"
    scope = call.receiver
    return unless Prism::CallNode === scope && !scope.arguments && !scope.block && !scope.safe_navigation?
    name = scope.receiver&.slice
    return unless name&.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
    hit.merge(model:name,scope:scope.name.to_s)
  end
end
if $PROGRAM_NAME==__FILE__
  app,root,ledger,facts,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest==data["boot"]
  routes = JSON.parse(File.read(facts)).fetch("routes")
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  dir = File.join(root,"sig/sigfactory")
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  JSON.parse(File.read(aligned)).each do |row|
    path = row["path"]
    next unless path.start_with?("app/controllers/")
    raise unless data["sources"][path]==row["sha"]
    tree = Prism.parse(texts.fetch(path))
    next unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      next unless Prism::StatementsNode === cls.body
      cls.body.body.grep(Prism::DefNode).reject(&:receiver).each do |fn|
        edges = MemberForward.member(routes,texts.fetch("config/routes.rb"),cls.constant_path.slice,fn.name.to_s) or next
        next unless fn.body
        queue = [fn.body]
        queue.each do |n|
          queue.concat(n.compact_child_nodes)
          hit = MemberForward.infer(n) or next
          model,name = hit.values_at(:model,:selector)
          next unless texts.values.sum { _1.scan(/(?<!\w)#{Regexp.escape(name)}(?!\w)/).size }==2
          rel = model.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
          file = File.join(dir,rel)
          next unless File.file?(file)
          sig = File.read(file)
          relation = "::#{model}::ActiveRecord_Relation"
          next unless sig.lines.any? { _1.include?("def self.#{hit[:scope]}:") && _1.chomp.end_with?("-> "+relation) }
          site = [n.location.start_offset,n.location.end_offset,name]
          pair = row["pairs"].select { |k,*| k==site }
          next unless pair.size==1 && pair.first.drop(1).all? { _1["method_decls"]==[relation+"#"+name] }
          section = sig.split("class "+relation+" < ",2).last.split(/^end$/,2).first
          target = section[/forwards_to: ::([\w:]+::ClassMethods)##{Regexp.escape(name)}\}/,1] or next
          next unless sig.include?("  extend ::#{target}\n")
          key = [target,"instance",name]
          next if data["evidence"].any? { _1["key"]==key }
          dest = target.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
          text = File.read(File.join(dir,dest))
          old = text.lines.map(&:chomp).find { _1.match?(/^  def #{Regexp.escape(name)}: \(untyped \w+\) /) } or next
          fresh = old.sub("(untyped ","(::String ")
          dst = File.join(out,dest)
          FileUtils.mkdir_p(File.dirname(dst))
          File.write(dst,text.sub(old,fresh))
          data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,hit:,edges:[],routes:edges,site:,
            receiver:relation,forwarder:Digest::SHA256.hexdigest(sig),
            assumes:"all calls via standard plural resource member dispatch, path id overrides query/body, no custom parameter, mutation, external controller invocation, dynamic dispatch or other callers; rebuild on input change"}}
          p [key,fresh]
        end
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
