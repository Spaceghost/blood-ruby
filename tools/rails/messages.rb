# frozen_string_literal: true
#
# Exchange a synthetic signed message with a second Ruby process. The
# test creates a fresh key for each run and writes no credentials to disk.
require "openssl"
require "active_support"
require "active_support/message_encryptor"

def check_round_trip(name, data)
  writer = OpenSSL::Cipher.new(name)
  raise unless writer.iv_len == 16 && writer.block_size == 16 && !writer.authenticated?
  writer.encrypt
  key = writer.random_key
  iv = writer.random_iv
  text = data.empty? ? writer.final : writer.update(data) + writer.final
  reader = OpenSSL::Cipher.new(name)
  reader.decrypt
  reader.key = key
  reader.iv = iv
  raise "CBC round trip" unless reader.update(text) + reader.final == data
end

mode = ARGV.fetch(0)
message = "Redmine \u00b7 issue 12"
def create_encryptor(key)
  ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-cbc", serializer: :json)
end
case mode
when "write"
  ["aes-128-cbc", "aes-256-cbc"].each do |name|
    ["".b, "a".b, "b".b * 16, "\x00\xff".b * 41].each { |data| check_round_trip(name, data) }
  end
  key = OpenSSL::Random.random_bytes(32)
  puts key.unpack1("H*")
  puts create_encryptor(key).encrypt_and_sign(message)
when "read"
  key = [STDIN.gets.chomp].pack("H*")
  actual = create_encryptor(key).decrypt_and_verify(STDIN.gets.chomp)
  raise "different message" unless actual == message
else
  abort "expected read or write"
end
