# frozen_string_literal: true

class Controller
  def initialize(array, replacement)
    @held = array
    @replacement = replacement
  end

  def call
    @held.replace(@replacement)
    true
  end
end

[[:token], [:foreign], [], [false], [nil]].product(%i[select find]).each do |replacement, mode|
  a = [:token]
  callback = Controller.new(a, replacement).method(:call)
  result = a.public_send(mode) { callback.call }
  expected = mode == :select ? [replacement.first] : :token
  raise [mode, replacement].inspect unless result == expected && a == replacement
end
