require_relative "measure"
source = ARGV.fetch(0)
paths = %w[example child sibling].map { "app/controllers/#{_1}_controller.rb" }
facts = Sigfactory::Facts.load("#{source}/.sigfactory/facts.json")
apis = {"redirect_to"=>["instrumentation","::Integer"],"head"=>["head","true"]}
runs = {}
[[],apis.keys,["head"],["redirect_to"]].each do |enabled|
  Dir.mktmpdir do |root|
    %w[Steepfile app test sig].each { FileUtils.cp_r("#{source}/#{_1}",root) }
    dir = "#{root}/sig/sigfactory"
    enabled.each do |name|
      file,type = apis.fetch(name)
      path = "#{dir}/action_controller/#{file}.rbs"
      File.write(path,File.read(path).sub(/^(  def #{name}: .* -> )untyped$/,'\1'+type))
    end
    rounds = []
    edits = {}
    5.times do
      r,edges,diag = measure(root,paths,facts,16)
      delta = {}
      r.each do |key,values|
        next if values.any? { Sigfactory::Results.unwritten(_1) }
        owner,name = key.delete_prefix("::").split("#")
        file = "#{owner.sub("Controller","_controller").downcase}.rbs"
        text = File.read("#{dir}/#{file}")
        old = "  def #{name}: () ?{ (?) -> untyped } -> untyped\n"
        next unless text.include?(old)
        new_line = old.sub(/untyped$/,"("+Sigfactory::Results.union(values)+")")
        File.write("#{dir}/#{file}",text.sub(old,new_line))
        delta[key] = [file,old,new_line]
      end
      rounds << {r:,edges:,diag:,delta:}
      edits.merge!(delta)
      break if delta.empty?
    end
    raise unless rounds.last[:delta].empty?
    p [enabled,edits.keys,rounds.last[:edges].size,rounds.last[:diag].map(&:size)]
    runs[enabled.join("+")] = {rounds:,edits:,hashes:signatures(dir)}
    next unless enabled.one?
    full = runs.fetch(apis.keys.join("+"))
    removed = (apis.keys-enabled).first
    edges = full[:rounds].last[:edges]
    lost = edges.map { _1[1] }.uniq.select { _1.end_with?("##{removed}") }
    raise unless lost.one?
    loop do
      more = edges.filter_map { |caller,target,*| caller if lost.include?(target) }.uniq - lost
      break if more.empty?
      lost.concat(more)
    end
    kept = full[:edits].except(*lost)
    raise unless kept == edits
    # Rebuild only edited lines from the surviving evidence and compare every file.
    kept.values.group_by(&:first).each do |file,lines|
      text = File.read("#{source}/sig/sigfactory/#{file}")
      lines.each { |_,old,new_line| text = text.sub(old,new_line) }
      raise unless text == File.read("#{dir}/#{file}")
    end
    runs[enabled.first][:lost] = lost
  end
end
File.write("#{source}/contracts.json",JSON.pretty_generate(runs))
