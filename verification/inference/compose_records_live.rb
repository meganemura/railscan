# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "compose_records"
require_relative "map_contract"
contracts = MapContract.new if ENV["MAP"]

include ComposeRecords
client_source = ENV["EXTERNAL"] ? CLIENT.sub(%q{"one"}, "yield") : CLIENT
if ENV["PROJECTION"]
  client_source = client_source.sub("{ |s| s.upcase }","{ _1.upcase }").sub("map { |word| word.size }","map(&:size)")
end
dependencies = ComposeRecords.dependencies(client_source)
source = ROW + BUFFER + client_source
record = FrozenGateway.relation(ROW) or raise
proof = FreshAppend.solve(BUFFER,generic:true).fetch(:pair)
puts JSON.generate(record:,proof:,dependencies:,client:Digest::SHA256.hexdigest(client_source))
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"sample.gemspec"),"Gem::Specification.new { |s| s.name = 'sample' }")
  File.write(File.join(root,"lib/sample.rb"),source)
  status,_,err = Shop.sigfactory(root,"init")
  raise err unless status.zero?
  File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(root,"rbs")
  raise err unless status.zero?
  entry,buffer,report = %w[entry buffer report].map { File.read(File.join(root,"sig/sigfactory/#{_1}.rbs")) }
  puts JSON.generate(entry:,buffer:,report:)
  client = report
  [:base,:record,:append,:both,:public].each do |mode|
    next if ENV["EXTERNAL"] && [:record,:append].include?(mode)
    client = report unless mode == :public
    r = [:record,:both].include?(mode) ? FrozenGateway.emit(record,storage: :partial) : entry
    b = [:base,:record].include?(mode) ? buffer : ComposeRecords.buffer_rbs(buffer,proof)
    9.times do |i|
      $stdout.flush
      next_client = client
      check = ENV["REPROBE"] && mode == :both ? client.gsub(/ -> ::Array\[untyped\]$/, " -> untyped") : client
      Probe.project(source,rbs:[r,b,check].join("\n"),facts:Shop.facts,app:Shop.app_signatures) do |project|
        bodies = project.results.to_h { [_1.name,_1.body] }
        diagnostics = project.diagnostics.map { |d,_| [d.line,d.message] }.sort
        calls = project.calls.map { |x| x.to_h.slice(:line,:name,:kind,:receiver_type,:reached) }
        maps = contracts && mode == :both ? contracts.derive(client_source,bodies) : {}
        maps = maps.select { |_,p| contracts.supported?(p,calls,(ROW+BUFFER).lines.size) } if ENV["DISPATCH"]
        puts JSON.generate(maps:,mode:,i:,client:,check:,bodies:,diagnostics:,calls:)
        enriched = bodies.merge(maps.transform_values { _1.fetch(:type) })
        next_client = ComposeRecords.update(client,enriched,dependencies) if mode == :both && diagnostics.empty?
      end
      break if next_client == client
      raise if i == 8
      client = next_client
    end
  end
end
