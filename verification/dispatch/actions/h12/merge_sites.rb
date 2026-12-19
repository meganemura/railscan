out=ARGV.fetch(0)
records={}
ARGV.drop(1).each do |name|
  File.read("#{out}/#{name}.tsv").split("\0").each do |record|
    head,src=record.split("\n\n",2)
    file,*lines=head.lines(chomp:true)
    raise unless src==File.read("#{out}/#{file}")
    rows=records[file]||={}
    lines.each do |line|
      offset,key,*types=line.split("\t")
      key = key.split(":").last if key.start_with?("guard:")
      key = key.delete_prefix("callback:")
      key = key.delete_prefix("host:")
      raise unless src.byteslice(Integer(offset),key.bytesize)==key
      raise unless types.size.between?(1,2)
      offset = [Integer(offset),key.bytesize]
      raise if rows.key?(offset) && rows[offset]!=line
      rows[offset]=line
    end
  end
end
File.write("#{out}/merged.tsv",records.map do |path,rows|
  [path,*rows.values].join("\n")+"\n\n"+File.read("#{out}/#{path}")
end.join("\0"))
p records.transform_values(&:size)
