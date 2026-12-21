# frozen_string_literal: true

require 'rspec'
require 'haproxy-tools'

describe 'config/haproxy.config global and default options' do
  let(:haproxy_conf) do
    parse_haproxy_config(template.render({ 'ha_proxy' => properties }))
  end

  let(:global) { haproxy_conf['global'] }
  let(:defaults) { haproxy_conf['defaults'] }

  let(:properties) { {} }

  context 'when ha_proxy.ssl_variant is an invalid value' do
    let(:properties) { { 'ssl_variant' => 'openss' } }

    it 'aborts rendering with a meaningful error message' do
      expect do
        template.render({ 'ha_proxy' => properties })
      end.to raise_error(/Unknown 'ssl_variant' option: openss\. Known options: 'openssl', 'awslc', 'awslc-fips'/)
    end
  end

  context 'when ha_proxy.include_haproxy_patches is an invalid value' do
    let(:properties) { { 'include_haproxy_patches' => 'nope' } }

    it 'aborts rendering with a meaningful error message' do
      expect do
        template.render({ 'ha_proxy' => properties })
      end.to raise_error(/Unknown 'include_haproxy_patches' option: nope\. Known options: true or false/)
    end
  end

  it 'renders a valid haproxy template' do
    expect do
      HAProxy::Parser.new.parse(template.render({}))
    end.not_to raise_error
  end

  it 'has expected defaults' do
    expect(defaults).to include('log global')
    expect(defaults).to include('option log-health-checks')
    expect(defaults).to include('option log-separate-errors')
    expect(defaults).to include('option http-server-close')
    expect(defaults).to include('option idle-close-on-response')
    expect(defaults).to include('option httplog')
    expect(defaults).to include('option forwardfor')
    expect(defaults).to include('option contstats')
  end

  it 'has expected global options' do
    expect(global).to include('daemon')
    expect(global).to include('user vcap')
    expect(global).to include('group vcap')
    expect(global).to include('spread-checks 4')
    expect(global).to include('stats timeout 2m')
  end

  context 'when ha_proxy.raw_config is provided' do
    it 'replaces the entire haproxy config contents' do
      expect(template.render({
        'ha_proxy' => {
          'raw_config' => 'custom_config'
        }
      })).to eq("custom_config\n")
    end
  end

  context 'when ha_proxy.syslog_server is provided' do
    let(:properties) do
      {
        'syslog_server' => '/my/server'
      }
    end

    it 'configures logging correctly' do
      expect(global).to include('log /my/server len 1024 format raw syslog info')
    end
  end

  context 'when ha_proxy.log_max_length is provided' do
    let(:properties) do
      {
        'log_max_length' => 9999
      }
    end

    it 'configures logging correctly' do
      expect(global).to include('log stdout len 9999 format raw syslog info')
    end
  end

  context 'when ha_proxy.log_format is provided' do
    let(:properties) do
      {
        'log_format' => 'custom-format'
      }
    end

    it 'configures logging correctly' do
      expect(global).to include('log stdout len 1024 format custom-format syslog info')
    end
  end

  context 'when ha_proxy.log_level is provided' do
    let(:properties) do
      {
        'log_level' => 'trace'
      }
    end

    it 'configures logging correctly' do
      expect(global).to include('log stdout len 1024 format raw syslog trace')
    end
  end

  context 'when ha_proxy.global_config is provided' do
    let(:properties) do
      {
        'global_config' => 'custom-global-config'
      }
    end

    it 'adds custom global config' do
      expect(global).to include('custom-global-config')
    end
  end

  context 'when ha_proxy.nbthread is provided' do
    let(:properties) do
      {
        'nbthread' => 7
      }
    end

    it 'sets nbthread' do
      expect(global).to include('nbthread 7')
    end
  end

  context 'when ha_proxy.ssl_min_ver is provided' do
    let(:properties) do
      {
        'ssl_min_ver' => 'TLSv1.2',
        'disable_tls_10' => true,
        'disable_tls_11' => true,
        'disable_tls_12' => true,
        'disable_tls_13' => true,
        'disable_tls_tickets' => true,
        'disable_frontend_tls_session_resumption' => false,
        'disable_backend_tls_session_resumption' => false
      }
    end

    it 'enables ssl-min-ver and ignores tls_disable_1* properties' do
      expect(global).to include('ssl-default-server-options ssl-min-ver TLSv1.2 no-tls-tickets')
      expect(global).to include('ssl-default-bind-options ssl-min-ver TLSv1.2 no-tls-tickets')
    end
  end

  context 'when ha_proxy.ssl_min_ver is not provided and ha_proxy.ssl_max_ver is provided' do
    let(:properties) do
      {
        'ssl_max_ver' => 'TLSv1.3',
        'disable_tls_10' => false,
        'disable_tls_11' => false,
        'disable_tls_12' => false,
        'disable_tls_13' => false,
        'disable_tls_tickets' => false,
        'disable_frontend_tls_session_resumption' => false,
        'disable_backend_tls_session_resumption' => false
      }
    end

    it 'ignores ssl-min/max-ver properties, tls_disable_1* properties are used' do
      expect(global).to include('ssl-default-server-options no-sslv3')
      expect(global).to include('ssl-default-bind-options no-sslv3')
    end
  end

  context 'when ha_proxy.ssl_min_ver and ha_proxy.ssl_max_ver are provided, TLS tickets are disabled by default' do
    let(:properties) do
      {
        'ssl_min_ver' => 'TLSv1.2',
        'ssl_max_ver' => 'TLSv1.3'
      }
    end

    it 'enables ssl-min/max-ver and ignores tls_disable_1* properties' do
      expect(global).to include('ssl-default-server-options ssl-min-ver TLSv1.2 ssl-max-ver TLSv1.3 no-tls-tickets')
      expect(global).to include('ssl-default-bind-options ssl-min-ver TLSv1.2 ssl-max-ver TLSv1.3 no-tls-tickets')
    end
  end

  context 'when ha_proxy.ssl_min_ver and ha_proxy.ssl_max_ver are provided, disable_tls_tickets=false' do
    let(:properties) do
      {
        'ssl_min_ver' => 'TLSv1.1',
        'ssl_max_ver' => 'TLSv1.2',
        'disable_tls_tickets' => false,
        'disable_frontend_tls_session_resumption' => false,
        'disable_backend_tls_session_resumption' => false
      }
    end

    it 'enables ssl-min/max-ver and ignores tls_disable_1* properties' do
      expect(global).to include('ssl-default-server-options ssl-min-ver TLSv1.1 ssl-max-ver TLSv1.2')
      expect(global).to include('ssl-default-bind-options ssl-min-ver TLSv1.1 ssl-max-ver TLSv1.2')
    end
  end

  context 'when ha_proxy.disable_tls_10 is provided' do
    let(:properties) do
      {
        'disable_tls_10' => true
      }
    end

    it 'disables TLS 1.0' do
      expect(global).to include('ssl-default-server-options no-sslv3 no-tlsv10 no-tls-tickets')
      expect(global).to include('ssl-default-bind-options no-sslv3 no-tlsv10 no-tls-tickets')
    end
  end

  context 'when ha_proxy.disable_tls_11 is provided' do
    let(:properties) do
      {
        'disable_tls_11' => true
      }
    end

    it 'disables TLS 1.1' do
      expect(global).to include('ssl-default-server-options no-sslv3 no-tlsv11 no-tls-tickets')
      expect(global).to include('ssl-default-bind-options no-sslv3 no-tlsv11 no-tls-tickets')
    end
  end

  context 'when ha_proxy.disable_tls_12 is provided' do
    let(:properties) do
      {
        'disable_tls_12' => true
      }
    end

    it 'disables TLS 1.2' do
      expect(global).to include('ssl-default-server-options no-sslv3 no-tlsv12 no-tls-tickets')
      expect(global).to include('ssl-default-bind-options no-sslv3 no-tlsv12 no-tls-tickets')
    end
  end

  context 'when ha_proxy.disable_tls_13 is provided' do
    let(:properties) do
      {
        'disable_tls_13' => true
      }
    end

    it 'disables TLS 1.3' do
      expect(global).to include('ssl-default-server-options no-sslv3 no-tlsv13 no-tls-tickets')
      expect(global).to include('ssl-default-bind-options no-sslv3 no-tlsv13 no-tls-tickets')
    end
  end

  context 'when ha_proxy.disable_tls_tickets is provided' do
    let(:properties) do
      {
        'disable_tls_tickets' => false,
        'disable_frontend_tls_session_resumption' => false,
        'disable_backend_tls_session_resumption' => false
      }
    end

    it 'enables TLS tickets when changed from default' do
      expect(global).to include('ssl-default-server-options no-sslv3')
      expect(global).to include('ssl-default-bind-options no-sslv3')
    end
  end

  [false, true].repeated_permutation(3).each do |tickets, frontend, backend|
    context "when disable_tls_tickets=#{tickets}, frontend resumption disabled=#{frontend}, backend resumption disabled=#{backend}" do
      let(:properties) do
        {
          'disable_tls_tickets' => tickets,
          'disable_frontend_tls_session_resumption' => frontend,
          'disable_backend_tls_session_resumption' => backend
        }
      end

      if tickets && (frontend || backend)
        it 'rejects mixing the legacy and new controls' do
          expect { global }.to raise_error(/disable_tls_tickets cannot be enabled with/)
        end
      else
        it 'configures frontend tickets independently and emits the option once' do
          options = global.find { |line| line.start_with?('ssl-default-bind-options ') }.split
          expect(options.count('no-tls-tickets')).to eq(tickets || frontend ? 1 : 0)
        end

        it 'configures backend tickets independently and emits the option once' do
          options = global.find { |line| line.start_with?('ssl-default-server-options ') }.split
          expect(options.count('no-tls-tickets')).to eq(tickets || backend ? 1 : 0)
        end

        it 'disables the frontend session cache only when requested' do
          expect(global.count('tune.ssl.cachesize 0')).to eq(frontend ? 1 : 0)
        end
      end
    end
  end

  it 'disables frontend and backend tickets without disabling the session cache by default' do
    expect(global).to include('ssl-default-bind-options no-sslv3 no-tls-tickets')
    expect(global).to include('ssl-default-server-options no-sslv3 no-tls-tickets')
    expect(global).not_to include('tune.ssl.cachesize 0')
  end

  context 'when the legacy control is enabled with the default new controls' do
    let(:properties) { { 'disable_tls_tickets' => true } }

    it 'disables tickets on both sides while preserving the session cache' do
      expect(global).to include('ssl-default-bind-options no-sslv3 no-tls-tickets')
      expect(global).to include('ssl-default-server-options no-sslv3 no-tls-tickets')
      expect(global).not_to include('tune.ssl.cachesize 0')
    end
  end

  %w[disable_frontend_tls_session_resumption disable_backend_tls_session_resumption].each do |name|
    context "when #{name} is enabled without disabling the legacy default" do
      let(:properties) { { name => true } }

      it 'rejects the conflicting configuration' do
        expect { global }.to raise_error(/disable_tls_tickets cannot be enabled with/)
      end
    end
  end

  %w[disable_tls_tickets disable_frontend_tls_session_resumption disable_backend_tls_session_resumption].each do |name|
    ['false', 0].each do |value|
      context "when #{name} is #{value.inspect}" do
        let(:properties) { { name => value } }

        it 'rejects non-boolean values with the property name' do
          expect { template.render({ 'ha_proxy' => properties }) }.to raise_error("ha_proxy.#{name} must be a boolean")
        end
      end
    end
  end

  context 'when ha_proxy.ssl_ciphers is provided' do
    let(:properties) do
      {
        'ssl_ciphers' => 'ECDHE-ECDSA-CHACHA20-POLY1305'
      }
    end

    it 'overrides the allowed ciphers' do
      expect(global).to include('ssl-default-server-ciphers ECDHE-ECDSA-CHACHA20-POLY1305')
      expect(global).to include('ssl-default-bind-ciphers ECDHE-ECDSA-CHACHA20-POLY1305')
    end
  end

  context 'when ha_proxy.ssl_ciphersuites is provided' do
    let(:properties) do
      {
        'ssl_ciphersuites' => 'TLS_AES_128_GCM_SHA256'
      }
    end

    it 'overrides the allowed ciphers' do
      expect(global).to include('ssl-default-server-ciphersuites TLS_AES_128_GCM_SHA256')
      expect(global).to include('ssl-default-bind-ciphersuites TLS_AES_128_GCM_SHA256')
    end
  end

  context 'when ha_proxy.max_connections is provided' do
    let(:properties) do
      {
        'max_connections' => 9999
      }
    end

    it 'sets the number of max connections' do
      expect(global).to include('maxconn 9999')
      expect(defaults).to include('maxconn 9999')
    end
  end

  context 'when ha_proxy.reload_hard_stop_after is provided' do
    let(:properties) do
      {
        'reload_hard_stop_after' => '30m'
      }
    end

    it 'sets hard-stop-after' do
      expect(global).to include('hard-stop-after 30m')
    end
  end

  context 'when ha_proxy.lua_scripts is provided' do
    let(:properties) do
      {
        'lua_scripts' => [
          '/var/vcap/packages/something/something/darkside.lua'
        ]
      }
    end

    it 'includes the external lua script' do
      expect(global).to include('lua-load /var/vcap/packages/something/something/darkside.lua')
    end
  end

  context 'when ha_proxy.lua_scripts_per_thread is provided' do
    let(:properties) do
      {
        'lua_scripts_per_thread' => [
          '/var/vcap/packages/something/something/darkside.lua'
        ]
      }
    end

    it 'includes the external lua script' do
      expect(global).to include('lua-load-per-thread /var/vcap/packages/something/something/darkside.lua')
    end
  end

  context 'when ha_proxy.default_dh_param is provided' do
    let(:properties) do
      {
        'default_dh_param' => 8888
      }
    end

    it 'sets tune.ssl.default-dh-param' do
      expect(global).to include('tune.ssl.default-dh-param 8888')
    end
  end

  context 'when ha_proxy.buffer_size_bytes is provided' do
    let(:properties) do
      {
        'buffer_size_bytes' => 7777
      }
    end

    it 'sets tune.bufsize' do
      expect(global).to include('tune.bufsize 7777')
    end
  end

  context 'when ha_proxy.max_rewrite is provided' do
    let(:properties) do
      {
        'max_rewrite' => 6666
      }
    end

    it 'sets tune.maxrewrite' do
      expect(global).to include('tune.maxrewrite 6666')
    end
  end

  context 'when ha_proxy.drain_enable is false' do
    let(:properties) do
      {
        'drain_enable' => false,
        'drain_frontend_grace_time' => 12
      }
    end

    it 'aborts with a meaningful error message' do
      expect { global }.to raise_error(/Conflicting configuration: drain_enable must be true to use drain_frontend_grace_time/)
    end
  end

  context 'when ha_proxy.connect_timeout is provided' do
    let(:properties) do
      {
        'connect_timeout' => 4
      }
    end

    it 'sets timeout connect in milliseconds' do
      expect(defaults).to include(/timeout connect\s+4000ms/)
    end
  end

  context 'when ha_proxy.client_timeout is provided' do
    let(:properties) do
      {
        'client_timeout' => 5
      }
    end

    it 'sets timeout client in milliseconds' do
      expect(defaults).to include(/timeout client\s+5000ms/)
    end
  end

  context 'when ha_proxy.server_timeout is provided' do
    let(:properties) do
      {
        'server_timeout' => 6
      }
    end

    it 'sets the timeout server in milliseconds' do
      expect(defaults).to include(/timeout server\s+6000ms/)
    end
  end

  context 'when ha_proxy.websocket_timeout is provided' do
    let(:properties) do
      {
        'websocket_timeout' => 7
      }
    end

    it 'sets the timeout tunnel in milliseconds' do
      expect(defaults).to include(/timeout tunnel\s+7000ms/)
    end
  end

  context 'when ha_proxy.keepalive_timeout is provided' do
    let(:properties) do
      {
        'keepalive_timeout' => 8
      }
    end

    it 'sets timeout http-keep-alive in milliseconds' do
      expect(defaults).to include(/timeout http-keep-alive\s+8000ms/)
    end
  end

  context 'when ha_proxy.request_timeout is provided' do
    let(:properties) do
      {
        'request_timeout' => 9
      }
    end

    it 'sets timeout http-request in milliseconds' do
      expect(defaults).to include(/timeout http-request\s+9000ms/)
    end
  end

  context 'when ha_proxy.queue_timeout is provided' do
    let(:properties) do
      {
        'queue_timeout' => 10
      }
    end

    it 'sets the timeout queue in milliseconds' do
      expect(defaults).to include(/timeout queue\s+10000ms/)
    end
  end

  context 'when ha_proxy.default_config is provided' do
    let(:properties) do
      {
        'default_config' => 'my default config'
      }
    end

    it 'appends the custom default config' do
      expect(defaults).to include('my default config')
    end
  end

  context 'when ha_proxy.backend_prefer_local_az is provided' do
    let(:properties) do
      {
        'backend_prefer_local_az' => true
      }
    end

    it 'enables the allbackups options' do
      expect(defaults).to include('option allbackups')
    end
  end

  context 'when ha_proxy.always_allow_body_http10 is true' do
    let(:properties) do
      {
        'always_allow_body_http10' => true
      }
    end

    it 'sets the global option' do
      expect(global).to include('h1-accept-payload-with-any-method')
    end
  end

  context 'when ha_proxy.enable_redispatch is true but retries missing' do
    let(:properties) do
      {
        'enable_redispatch' => true
      }
    end

    it 'throws an error because retries are missing' do
      expect { defaults }.to raise_error(/Conflicting configuration: enable_redispatch works only with retries > 0/)
    end
  end

  context 'when ha_proxy.enable_redispatch is true and retries are enabled' do
    let(:properties) do
      {
        'enable_redispatch' => true,
        'retries' => 1
      }
    end

    it 'enables redispatching in the default section and sets retries' do
      expect(defaults).to include('option redispatch')
      expect(defaults).to include('retries 1')
    end
  end
end
