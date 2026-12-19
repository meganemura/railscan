require "json"
JSON.parse(File.read("sites.json")).each do |name,key,*|
  file = "app/models/#{name.underscore}.rb"
  src = File.read(file).delete_suffix("end\n")
  File.write(file,src + <<~RB)
    def self.lookup!(value)
      public_send(:find_by!, #{key}: value)
    end
    def self.optional(value)
      public_send(:find_by, #{key}: value)
    end
    def self.by_fields!(fields)
      find_by!(fields)
    end
    def self.by_required(value)
      find_by(#{key}: value) || raise(ActiveRecord::RecordNotFound)
    end
    end
  RB
end
