require "sigfactory"
require "scarp"
require "sigfactory/scarp_project"
require "tmpdir"
require "fileutils"
require "digest"
source = ARGV.fetch(0)
path = "app/controllers/example_controller.rb"
facts = Sigfactory::Facts.load("#{source}/.sigfactory/facts.json")
def measure(root,path,facts)
  [Sigfactory::Project,Sigfactory::ScarpProject].map do |klass|
    project = klass.new(root)
    project.reading(facts.libraries.loaded)
    results = project.results([path]).map(&:to_h).sort_by { _1[:line] }
    file = project.call_files([path]).first
    calls = file.fetch("calls").map do |c|
      c.slice("start","end","method_name","receiver_type","method_decls","return_type","kind")
    end.sort_by { _1.fetch("start").values_at("line","column") + [_1["method_name"]] }
    raise unless project.failed.empty?
    {results:,calls:,diagnostics:file.fetch("diagnostics")}
  end
end

Dir.mktmpdir do |root|
  %w[Steepfile app test sig].each { FileUtils.cp_r("#{source}/#{_1}",root) }
  sig = "#{root}/sig/sigfactory"
  controller = "#{sig}/example_controller.rbs"
  api = "#{sig}/action_controller/instrumentation.rbs"
  original = File.read(api)
  base = File.read(controller)
  rounds = []
  5.times do |i|
    left,right = measure(root,path,facts)
    raise (left[:calls]-right[:calls]).inspect unless left[:calls] == right[:calls] && left[:calls].size == 13
    projected = ->(rows) { rows.map { _1.values_at(:owner,:line,:name,:body,:returns) } }
    raise [projected.call(left[:results]),projected.call(right[:results])].inspect unless projected.call(left[:results]) == projected.call(right[:results]) && left[:results].size == 7
    text = File.read(controller)
    edits = {}
    left[:results].each do |r|
      values = [r[:body],*r[:returns]]
      next if values.any? { Sigfactory::Results.unwritten(_1) }
      type = Sigfactory::Results.union(values)
      line = "  def #{r[:name]}: () ?{ (?) -> untyped } -> "
      if text.include?(line+"untyped\n")
        text = text.sub(line+"untyped\n",line+"("+type+")"+"\n")
        edits[r[:name]] = type
      end
    end
    p [i,edits,[left,right].map { _1[:diagnostics].size }]
    rounds << {left:,right:,edits:,rbs:File.read(controller)}
    if i.zero?
      raise unless edits.empty?
      redirects = left[:calls].select { _1["method_name"] == "redirect_to" }
      raise unless redirects.size == 2 && redirects.all? { _1["method_decls"] == ["::ActionController::Instrumentation#redirect_to"] }
      File.write(api,original.sub(/^(  def redirect_to: .* -> )untyped$/,'\1::Integer'))
    else
      RBS::Parser.parse_signature(text)
      File.write(controller,text)
    end
  end
  raise unless rounds.map { _1[:edits].keys.sort } == [[],%w[build index],%w[forward make],%w[twice],[]]
  file = "#{root}/#{path}"
  hashes = [file,api,controller,"#{sig}/coupon.rbs","#{sig}/order.rbs"].to_h do |f|
    [f.delete_prefix(root+"/"),Digest::SHA256.file(f).hexdigest]
  end
  rounds.each do |r|
    [:left,:right].each do |k|
      raise unless r[k][:diagnostics] == rounds.first[k][:diagnostics]
      raise unless r[k][:calls].map { _1.except("return_type") } == rounds.first[k][:calls].map { _1.except("return_type") }
    end
  end
  File.write(api,original)
  stale = measure(root,path,facts)
  stale.each do |r|
    p r[:results].map { _1.values_at(:name,:body,:returns) }
    raise unless r[:results].select { _1[:returns].include?("untyped") }.map { _1[:name] } == %w[build index]
    raise unless r[:results].none? { _1[:body] == "untyped" }
  end
  File.write(controller,base)
  fresh = measure(root,path,facts)
  raise unless fresh == rounds.first.values_at(:left,:right)
  report = {rounds:,stale:,fresh:,hashes:,accepted:false,
    premise:"normal Rails Instrumentation#redirect_to returns Integer, no application override"}
  File.write("#{source}/rounds.json",JSON.pretty_generate(report))
end
