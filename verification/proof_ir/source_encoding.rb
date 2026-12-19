# frozen_string_literal: true

require "prism"
require "ripper"

# Archive bytes have no external encoding. Give both readers Ruby's source
# default, letting each handle BOM, shebang and magic comments independently.
module SourceEncoding
  class Refused < StandardError; end

  def self.read(source)
    input = source.dup.force_encoding(Encoding::UTF_8)
    parsed = Prism.parse(input)
    parser = Ripper.new(input)
    parser.parse
    validate(input, parsed, parser)
    [input, parsed]
  rescue ArgumentError, EncodingError, SyntaxError => e
    raise Refused, "source decoding or parse failure (#{e.class})"
  end

  def self.validate(input, parsed, parser)
    encoding = parsed.source.encoding
    raise Refused, "encoding disagreement: Prism #{encoding}, Ripper #{parser.encoding}" unless encoding == parser.encoding
    raise Refused, "invalid bytes for #{encoding}" unless input.dup.force_encoding(encoding).valid_encoding?
    raise Refused, "Prism rejected source" unless parsed.success?
    raise Refused, "Ripper rejected source" if parser.error?
  end
end
