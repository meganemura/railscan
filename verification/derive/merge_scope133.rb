# frozen_string_literal: true
require_relative "project133"

module MergeScope133
  extend self
  def find_method(source,owner)
    methods = RBS::Parser.parse_signature(source).last.select { _1.respond_to?(:name) && _1.name.to_s == owner }
      .flat_map(&:members).select { _1.respond_to?(:name) && _1.name == :paginate }
    raise "ambiguous method" unless methods.one?
    m = methods.first
    raise "shape" unless m.kind == :instance && m.visibility == :private && m.overloads.one?
    sig = m.overloads.first.method_type
    f = sig.type
    raise "parameter" unless f.required_positionals.one? && f.required_positionals.first.name == :scope &&
      !f.has_keyword? && !f.rest_positionals && f.optional_positionals.empty? && f.trailing_positionals.empty? &&
      sig.type_params.empty? && sig.block&.location&.source == "?{ (?) -> untyped }"
    [m,f.required_positionals.first.type,f.return_type]
  end

  def supplement(input,ids,arm,dir)
    _,stats = Project133.render(input,ids,arm)
    details = []
    output = []
    input[:groups].each do |g|
      owner,single,name = g[:key]
      next unless !single && name == "paginate" && %w[::StoriesController ::TopicsController].include?(owner)
      arg,result = g[:slots]
      next unless g[:slots].length == 2 && stats[:partial].include?(arg[:index]) &&
        input[:reserved].include?(result[:index]) && g[:matched]
      file = owner == "::StoriesController" ? "stories_controller.rbs" : "topics_controller.rbs"
      raw = File.read(File.join(dir,file))
      m,t,ret = find_method(raw,owner)
      raise "return drift" unless ret.to_s == result[:proposed]
      entry = {index:arg[:index],owner:owner,existing:t.to_s,expected:arg[:proposed],sha:Digest::SHA256.hexdigest(raw)}
      details << entry
      unless t.to_s == "untyped"
        entry[:status] = "preserve_existing"
        next
      end
      scope = owner == "::StoriesController" ? "_StoryPage" : "_TopicPage"
      raise "scope" unless arg[:proposed] == "::#{scope}Scope"
      helpers = RBS::Parser.parse_signature(File.read(arm)).last.select { |d| d.name.interface? && d.name.to_s.start_with?(scope) }
      raise unless helpers.size == 5
      offset = t.location.start_pos - m.location.start_pos
      line = m.location.source.dup
      line[offset,t.location.source.length] = arg[:proposed]
      fragment = "class #{owner}\n  #{line}\nend\n"
      _,new_type,new_ret = find_method(fragment,owner)
      raise unless new_type.to_s == arg[:proposed] && new_ret.to_s == ret.to_s
      output.concat(helpers.map { _1.location.source })
      output << fragment
      entry[:status] = "conditional"
    end
    text = output.join("\n")
    RBS::Parser.parse_signature(text)
    [text,details]
  end
end

if $PROGRAM_NAME == __FILE__
  stage,arm,dir,out = ARGV
  input = JSON.parse(File.read("#{stage}/input.json"),symbolize_names:true)
  ids = Stage133.run(input)
  raise unless ids == JSON.parse(File.read("#{stage}/summary.json")).fetch("conditional")
  text,details = MergeScope133.supplement(input,ids,arm,dir)
  Dir.mkdir(out)
  File.write("#{out}/replacement.rbs",text)
  File.write("#{out}/scope.json",JSON.generate(details))
  p details
end
