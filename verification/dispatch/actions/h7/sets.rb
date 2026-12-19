# Read the historical fixture with the matching facts reader only.
require 'sigfactory'
include Sigfactory
facts=Facts.load(ARGV.fetch(0))
data=[*Signatures.reader_declarations(facts).map(&:to_a),Signatures.column_writes(facts).transform_values(&:to_a)]
File.write(ARGV.fetch(1),JSON.generate(data))
