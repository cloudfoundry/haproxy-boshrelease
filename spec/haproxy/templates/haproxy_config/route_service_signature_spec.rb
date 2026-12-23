# frozen_string_literal: true

require 'rspec'

describe 'config/haproxy.config route service signatures' do
  let(:properties) do
    { 'ssl_pem' => 'ssl pem contents', 'enable_4443' => true, 'forward_true_client_ip_header' => 'always_set' }
  end

  let(:config) { parse_haproxy_config(template.render({ 'ha_proxy' => properties })) }

  %w[http-in https-in wss-in].each do |name|
    it "rejects malformed signatures on #{name} even without route service forwarding" do
      frontend = config.fetch("frontend #{name}")
      expect(frontend).to include(
        'acl invalid_route_service_signature req.fhdr_cnt(X-Cf-Proxy-Signature) gt 1',
        'acl invalid_route_service_signature req.fhdr(X-Cf-Proxy-Signature) -m len 0',
        'acl invalid_route_service_signature req.fhdr(X-Cf-Proxy-Signature) -m sub ,',
        'http-request deny deny_status 400 if invalid_route_service_signature'
      )
    end
  end
end
