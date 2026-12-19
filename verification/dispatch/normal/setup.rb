require "prism"
require "json"
require "fileutils"
require "digest"
root,shop = ARGV
rows = []
Dir.glob("#{root}/app/models/*.rb").sort.each do |file|
  src = File.read(file)
  parsed = Prism.parse(src)
  next unless parsed.success?
  parsed.value.statements.body.grep(Prism::ClassNode).each do |klass|
    owner = klass.constant_path.slice
    next unless owner.match?(/\A[A-Z][a-z]+\z/) && klass.superclass&.slice == "ApplicationRecord"
    klass.body.body.grep(Prism::DefNode).each do |node|
      next unless node.receiver.is_a?(Prism::SelfNode) && node.name == :/
      key = node.parameters&.requireds&.first&.slice
      next unless key&.match?(/\A[a-z_]+\z/)
      body = "def self./(#{key})\n    find_by! #{key}:\n  end"
      next unless node.slice == body
      rows << [owner,key,node.location.start_line,Digest::SHA256.hexdigest(body)]
      owner = "Replay#{owner}" if File.exist?("#{shop}/app/models/#{owner.downcase}.rb")
      rows.last[0] = owner
      path = owner.gsub(/([a-z])([A-Z])/,'\1_\2').downcase
      File.write("#{shop}/app/models/#{path}.rb","class #{owner} < ApplicationRecord\n  #{body}\nend\n")
    end
  end
end
raise unless rows.size == 5
File.write("#{shop}/sites.json",JSON.generate(rows))
