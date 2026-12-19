require "sigfactory"
require "json"
include Sigfactory
facts=Facts.load(ARGV.fetch(0))
writer=Signatures::Writer.new(facts,Declarations.new)
writer.own_methods
rows=writer.own_parameters.map{|t| t.to_h.merge(parameters:t.parameters.map(&:to_h))}
File.write(ARGV.fetch(1),JSON.generate(rows))
p rows.size
