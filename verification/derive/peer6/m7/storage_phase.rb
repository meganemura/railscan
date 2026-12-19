require_relative "return_replay"
app,base,out,lib=ARGV
pins={
 "#{base}/ledger.json"=>"18a6bacbfb4f7c44b22f4381359e8a9e26621f71b8353fb930be139e15028aab",
 "#{lib}/activestorage_lib_active_storage_engine.rb"=>"c0be98448b120582e1464e51483bab07aee6f8dff6e9528d37c67f438d7fc5bb",
 "#{lib}/activestorage_lib_active_storage_service.rb"=>"4555520831aec1c070659364d9f455325a0ab8d90698ef7b74cd8265cbd9303e",
 "#{lib}/activestorage_lib_active_storage_service_disk_service.rb"=>"c7a35d3c3f7f1df155470276af7c72bb6c5c503a58dd0c5a73b4611c9ce6bef6",
 "#{lib}/activestorage_lib_active_storage_service_registry.rb"=>"692364b5c0d8465c03ad82f4740b6daaa29818186888cc5fafbef3821f0fa0b1",
 "#{lib}/activemodel_lib_active_model_callbacks.rb"=>"49a4fd80bb335a443d11b5d4ab86f97a4cb17a8e364bf8cc25f444cdee9d642e",
 "tmp/r91/as_locked/activesupport/lib/active_support/callbacks.rb"=>"8f69f2526606cd977482a1e14956066d9c18ae535231f090c627557448b65505",
 "tmp/r91/rails/activestorage/app/models/active_storage/attachment.rb"=>"b7b936d55f2837b2bb396d336bb436663befffa523b409a4b29d9bb5f1cd701c",
 "#{app}/config/storage.yml"=>"22c036660f4584067984fb0d66df0e18611fa07fe275313096f676d4313c55e4",
 "#{app}/config/environments/test.rb"=>"1b231e764a18e2c2b7d0ca7f41fd01f5e5f37b2c72a24dfb6a976478e33a7057",
 "#{app}/config/environments/development.rb"=>"ae729b73241ac45fd8344d1567f3d322c4855abdd63c44d580444874f3c69884",
 "#{app}/config/environments/production.rb"=>"b6487683b77e5ecca7be7a6dbb2aa237f65434e22a468e92ae50f7b50aca1d94"}
pins.each{|f,s|pin(f,s)}
sites={
 "::ActiveStorage::Blob.service"=>["service","::ActiveStorage::Service::DiskService",[100,101]],
 "::ActiveStorage::Blob.services"=>["services","::ActiveStorage::Service::Registry",[100]]}
%w[before around after].each do |phase|
  sites["::ActiveStorage::Attachment.#{phase}_upload"]=["register","::Array[singleton(::ActiveStorage::Attachment)]",[102,103]]
end
links,after,rows=return_replay(base,out,sites) do
  path="#{out}/sig/active_storage/service.rbs"
  raise if File.exist?(path)
  File.write(path,<<~RBS)
    class ::ActiveStorage::Service
    end
    class ::ActiveStorage::Service::DiskService < ::ActiveStorage::Service
    end
    class ::ActiveStorage::Service::Registry
    end
  RBS
end
good=rows.map{|r|{kind:r[:body],cert:r[:cert]}}
bad=good.flat_map do |row|
  c=row[:cert]
  ([{resolved:"other"},{decoded:"untyped"}]+c[:needs].map{|k|{active:c[:needs]-[k]}}).map{|v|row.merge(cert:c.merge(v))}
end
file="#{out}/cases.json"
File.write(file,JSON.generate(good+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"StoragePhase.lean"),file)
raise log[0,250] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*good.size+[false]*bad.size
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,sites:sites,links:links,rules:{},
  dependencies:{100=>"post-init registry",101=>"configured disk service",102=>"standard callback chain",103=>"no attachment descendants"},
  requires:["manual pinned source correspondence and nominal Rails declarations",
    "no configuration overrides, test swaps or mutable service writes",
    "receiver-preserving reverse_each and no nonlocal exits, stable scoped dispatch"]}))
stats=after.values.filter_map{|_,m,l|slots(m).values if l}
p [links.size,bad.size,stats.flatten.count(true),stats.map{|a|a.all? ? :full : a.any? ? :partial : :empty}.tally]
