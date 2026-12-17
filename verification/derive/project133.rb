# frozen_string_literal: true
require_relative "stage133"

module Project133
  extend self
  # Standalone candidate signatures. A partial method needs an upstream-aware
  # merge, so do not copy an existing signature into the additions.
  def render(input,ids,path)
    raw = File.binread(path)
    raise "wrong source RBS" unless Digest::SHA256.hexdigest(raw) ==
      "e1a2a6dd0791991bd7b28bd3d539b4089425066ff23a00fbc6bdd836cd5fdf7e"
    decls = RBS::Parser.parse_signature(raw).last
    selected = input[:groups].select { |g| g[:slots].all? { ids.include?(_1[:index]) } }
    wanted = selected.to_h { [_1[:key],_1] }
    raise unless wanted.size == selected.size
    catalog = JSON.parse(File.read("#{__dir__}/catalog133.json"))
    support = []
    decoded = {}
    used = []
    witness = {}
    parts = []
    decls.each do |d|
      next if d.name.interface?
      members = d.members.filter_map do |m|
        key = [d.name.to_s,m.kind == :singleton,m.name.to_s]
        g = wanted.delete(key)
        next unless g
        sig = m.overloads.fetch(0).method_type
        f = sig.type
        raise unless m.overloads.one? && !f.has_keyword? && !f.rest_positionals &&
          f.optional_positionals.empty? && f.trailing_positionals.empty?
        types = f.required_positionals.map { _1.type.to_s } + [f.return_type.to_s]
        raise "decoded slots #{key}" unless types == g[:slots].map { _1[:proposed] }
        raise unless g[:slots].all? { catalog.fetch(_1[:index].to_s).last == (m.visibility || :public).to_s }
        support << "_StoryPage" if types.include?("::_StoryPageScope")
        support << "_TopicPage" if types.include?("::_TopicPageScope")
        used.concat(g[:slots].map { _1[:index] })
        witness[key] = g[:slots].map { _1[:index] }.zip(types)
        decoded[key] = m.location.source
        "  #{m.location.source}"
      end
      next if members.empty?
      parts << [d.location.source.lines.first.chomp,*members,"end"].join("\n")
    end
    raise "missing signature" unless wanted.empty?
    helpers = decls.select { |d| d.name.interface? && support.any? { d.name.to_s.start_with?(_1) } }
    output = (helpers.map { _1.location.source } + parts).join("\n")
    output << "\n" unless output.empty?
    reparse = RBS::Parser.parse_signature(output).last
    roundtrip = reparse.reject { _1.name.interface? }.flat_map do |d|
      d.members.map { |m| [[d.name.to_s,m.kind == :singleton,m.name.to_s],m.location.source] }
    end
    raise "roundtrip" unless roundtrip.size == decoded.size && roundtrip.to_h == decoded
    signatures = selected.map { witness.fetch(_1[:key]) }
    Dir.mktmpdir do |dir|
      path = "#{dir}/input.json"
      File.write(path,JSON.generate(input))
      log,ok = Open3.capture2("lean","--run","#{__dir__}/Bridge133.lean",path,"projection")
      raise "projection differs" unless ok.success? && JSON.parse(log.lines.last) == signatures
    end
    [output,{signatures:signatures,methods:decoded.size,slots:used.sort,partial:ids-used,helpers:helpers.size,verified:[]}]
  end
end

if $PROGRAM_NAME == __FILE__
  dir,source,out = ARGV
  input = JSON.parse(File.read("#{dir}/input.json"),symbolize_names:true)
  ids = Stage133.run(input)
  raise "stale stage" unless ids == JSON.parse(File.read("#{dir}/summary.json")).fetch("conditional")
  rbs,stats = Project133.render(input,ids,source)
  Dir.mkdir(out)
  File.write("#{out}/conditional.rbs",rbs)
  stats[:sha] = [source,"#{dir}/input.json","#{out}/conditional.rbs"].map { Bridge133.sha(_1) }
  File.write("#{out}/projection.json",JSON.generate(stats))
  p stats.except(:slots,:signatures).merge(slots:stats[:slots].size)
end
