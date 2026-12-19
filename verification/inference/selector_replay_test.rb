# frozen_string_literal: true
require "json"
require_relative "selector_replay"
texts = ARGV.to_h { |path| ["lib/"+File.basename(path),File.read(path)] }
proof = SelectorReplay.candidates(texts).fetch(0)
raise unless proof[:patterns].sort == [[nil,"_path"],[nil,"_url"]]
raise unless SelectorReplay.candidates(texts.merge("x"=>"define_url_helper x, :evil, a, b")).empty?
puts JSON.generate(proof)
