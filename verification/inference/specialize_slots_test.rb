# frozen_string_literal: true
require_relative "specialize_slots"

sig = "[A] (A value) -> (::String | A)"
slots = {"value"=>"::String?", "return"=>"::String?"}
raise unless SpecializeSlots.compare(sig,slots)
raise if SpecializeSlots.compare(sig,slots.merge("value"=>"::Integer?"))
raise if SpecializeSlots.compare(sig,slots.merge("return"=>"::String"))
raise if SpecializeSlots.compare(sig,slots.merge("value"=>"untyped"))
raise if SpecializeSlots.compare("[A < ::Integer] (A value) -> (::String | A)",slots)
raise if SpecializeSlots.compare(sig,slots.except("value"))
puts "specialization OK"
