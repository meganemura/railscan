require "digest"
require "json"

# Read only the named exports, pinned by a name => SHA256 manifest.
dir,manifest = ARGV
hashes = JSON.parse(File.read(manifest))
abort "empty manifest" if hashes.empty?
out = {}
hashes.each do |name,sha|
  raise "stage" unless name.match?(/\A[a-zA-Z0-9_-]+\z/)
  bytes = File.binread(File.join(dir,"#{name}.tsv")).force_encoding("UTF-8")
  raise "stage digest #{name}" unless Digest::SHA256.hexdigest(bytes) == sha
  lines = bytes.lines(chomp: true)
  raise "header" unless lines.shift.split("\t") == %w[owner singleton name slot type place]
  out[name] = lines.each_with_index.map do |line,index|
    fields = line.split("\t",-1)
    raise "fields" unless fields.size == 6
    owner,side,method,slot,type,place = fields
    file,sep,number = place.rpartition(":")
    raise "place" if sep.empty? || file.empty? || !number.match?(/\A[0-9]+\z/)
    {owner: owner,singleton: {"true"=>true,"false"=>false}.fetch(side),name: method,slot: slot,
     type: type,place: place,file: file,line: Integer(number,10),stage_sha: sha,tsv_line: index+2}
  end
end
puts JSON.generate(out)
