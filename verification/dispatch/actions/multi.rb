require_relative "measure"
source = ARGV.fetch(0)
paths = %w[example child sibling].map { "app/controllers/#{_1}_controller.rb" }
facts = Sigfactory::Facts.load("#{source}/.sigfactory/facts.json")
Dir.mktmpdir do |root|
  %w[Steepfile app test sig].each { FileUtils.cp_r("#{source}/#{_1}",root) }
  dir = "#{root}/sig/sigfactory"
  base = signatures(dir)
  api = "#{dir}/action_controller/instrumentation.rbs"
  original = File.read(api)
  before = measure(root,paths,facts)
  File.write(api,original.sub(/^(  def redirect_to: .* -> )untyped$/,'\1::Integer'))
  rounds = []
  changed = {}
  5.times do
    results,edges,diagnostics = measure(root,paths,facts)
    raise unless edges.map { _1.take(6) } == before[1].map { _1.take(6) } && diagnostics == before.last
    edits = {}
    results.each do |key,values|
      next if values.any? { Sigfactory::Results.unwritten(_1) }
      owner,name = key.delete_prefix("::").split("#")
      file = "#{dir}/#{owner.sub("Controller","_controller").downcase}.rbs"
      text = File.read(file)
      line = "  def #{name}: () ?{ (?) -> untyped } -> "
      next unless text.include?(line+"untyped\n")
      output = line+"("+Sigfactory::Results.union(values)+")\n"
      RBS::Parser.parse_signature("class X\n#{output}end")
      File.write(file,text.sub(line+"untyped\n",output))
      edits[key] = [file.delete_prefix(dir+"/"),line+"untyped\n",output]
    end
    p [edges.size,edits.keys,diagnostics.map(&:size)]
    rounds << [results,edges,edits]
    changed.merge!(edits)
    break if edits.empty?
  end
  raise unless changed.size == 7 && rounds.last.last.empty?
  File.write(api,original)
  lost = ["::ActionController::Instrumentation#redirect_to"]
  layers = []
  loop do
    affected = before[1].filter_map { |k,target,*| k if lost.include?(target) }.uniq - lost
    break if affected.empty?
    lost.concat(affected)
    layers << affected
  end
  preserved = lost.drop(1) - changed.keys
  p [layers,preserved]
  raise unless preserved.sort == %w[::ChildController#independent ::ChildController#retained] && (changed.keys-lost).empty?
  lost.intersection(changed.keys).each do |key|
    file,old,new_line = changed.fetch(key)
    path = "#{dir}/#{file}"
    File.write(path,File.read(path).sub(new_line,old))
  end
  raise unless signatures(dir) == base && measure(root,paths,facts) == before
  hashes = paths.to_h { [_1,Digest::SHA256.file("#{root}/#{_1}").hexdigest] }
  File.write("#{source}/multi.json",JSON.pretty_generate({hashes:,base:,before:,rounds:,layers:,preserved:,accepted:false}))
end
