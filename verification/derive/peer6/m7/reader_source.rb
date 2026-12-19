require "digest"
def reader_source(app,row)
  expected={
    "::EmbedProvider"=>"8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec",
    "::Oauth::ClientMetadataDocument"=>"e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74",
    "::Oauth::Error"=>"3f5015c9fba16c0ec54f6fd8f0f7858126a6fdf85d4f5c1c1ae84cd0e6b86072",
    "::QrCodeLink"=>"189228f7e5172129c3e739c3ad7c5a74ecb468647a6956f16c57143909deaec9"}
  src=File.read(File.join(app,row.fetch("path")))
  raise unless Digest::SHA256.hexdigest(src)==expected.fetch(row.fetch("owner"))
  src
end
