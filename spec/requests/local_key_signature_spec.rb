# frozen_string_literal: true

require 'rails_helper'

# Academy: the ActivityPub Explorer signs its fetches with the instance actor's key. Under
# authorized fetch (v5's default 'actors' mode) a fetch of a local actor loops back to us,
# so signature verification has to accept our own keys -- on GET and HEAD only.
RSpec.describe 'Signatures made with a local key' do
  let(:student) { Fabricate(:account, username: 'student') }
  let(:instance_actor) { Account.representative }

  def sign(keypair, method, path, headers: {}, body: nil)
    headers = headers.merge('Date' => Time.now.utc.httpdate, 'Host' => Rails.configuration.x.local_domain)
    headers['Digest'] = "SHA-256=#{Digest::SHA256.base64digest(body)}" unless body.nil?
    names = ['(request-target)', 'Host', 'Date', *('Digest' unless body.nil?)]
    signed = headers.merge('(request-target)' => "#{method} #{path}")
    string = names.map { |name| "#{name.downcase}: #{signed[name]}" }.join("\n")
    signature = Base64.strict_encode64(keypair.keypair.sign(OpenSSL::Digest.new('SHA256'), string))

    headers.merge('Signature' => "keyId=\"#{keypair.full_uri}\",algorithm=\"rsa-sha256\",headers=\"#{names.join(' ').downcase}\",signature=\"#{signature}\"")
  end

  def actor_headers(keypair, **)
    sign(keypair, 'get', account_path(student), headers: { 'Accept' => 'application/activity+json' }, **)
  end

  context 'with authorized fetch in its default actors mode' do
    it 'rejects an unsigned GET of a local actor' do
      get account_path(student), headers: { 'Accept' => 'application/activity+json' }

      expect(response).to have_http_status(401)
    end

    it 'serves a GET signed with the instance actor key' do
      keypair = instance_actor.keypairs.first
      expect(keypair.full_uri).to start_with("#{ActivityPub::TagManager.instance.uri_for(instance_actor)}#")

      get account_path(student), headers: actor_headers(keypair)

      expect(response).to have_http_status(200)
      expect(response.parsed_body).to include(preferredUsername: 'student')
    end

    it 'serves a GET signed with a student account key' do
      get account_path(student), headers: actor_headers(student.keypairs.first)

      expect(response).to have_http_status(200)
    end

    it 'serves a HEAD signed with a local key' do
      headers = sign(instance_actor.keypairs.first, 'head', account_path(student), headers: { 'Accept' => 'application/activity+json' })
      head account_path(student), headers: headers

      expect(response).to have_http_status(200)
    end

    it 'rejects a GET with a tampered signature' do
      headers = actor_headers(instance_actor.keypairs.first)
      headers['Signature'] = headers['Signature'].sub(/signature="(.)/) { "signature=\"#{Regexp.last_match(1) == 'A' ? 'B' : 'A'}" }

      get account_path(student), headers: headers

      expect(response).to have_http_status(401)
    end

    it 'rejects a GET signed by a key that is not the one named in keyId' do
      forged = actor_headers(instance_actor.keypairs.first)
      forged['Signature'] = forged['Signature'].sub(/keyId="[^"]+"/, "keyId=\"#{student.keypairs.first.full_uri}\"")

      get account_path(student), headers: forged

      expect(response).to have_http_status(401)
    end

    it 'rejects a GET signed with a key id of a local account that does not exist' do
      headers = actor_headers(student.keypairs.first)
      headers['Signature'] = headers['Signature'].sub(ActivityPub::TagManager.instance.uri_for(student), "https://#{Rails.configuration.x.local_domain}/users/nobody")

      get account_path(student), headers: headers

      expect(response).to have_http_status(401)
    end

    it 'still rejects a POST to a local inbox signed with a local key' do
      body = '{}'
      post account_inbox_path(account_username: student.username), params: body, headers: sign(instance_actor.keypairs.first, 'post', account_inbox_path(account_username: student.username), body: body)

      expect(response).to have_http_status(401)
    end

    it 'still rejects a POST to the shared inbox signed with a student key' do
      body = '{}'
      post inbox_path, params: body, headers: sign(student.keypairs.first, 'post', inbox_path, body: body)

      expect(response).to have_http_status(401)
    end
  end
end
