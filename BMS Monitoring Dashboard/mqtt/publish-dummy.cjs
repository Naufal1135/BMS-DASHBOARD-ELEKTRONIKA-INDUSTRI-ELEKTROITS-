const fs = require('node:fs');
const path = require('node:path');

async function main() {
  const password = process.env.BMS_TEST_MQTT_PASSWORD;
  if (!password) throw new Error('Isi BMS_TEST_MQTT_PASSWORD sebelum mengirim.');

  const runtime = process.env.NODE_RED_MODULE_DIR || path.join(process.env.APPDATA, 'npm/node_modules/node-red');
  const mqtt = require(require.resolve('mqtt', { paths: [runtime] }));
  const host = process.env.BMS_MQTT_HOST || '127.0.0.1';
  const port = process.env.BMS_MQTT_PORT || '8883';
  const caPath = process.env.BMS_MQTT_CA_PATH || path.join(__dirname, '.local', 'broker.pem');
  const client = await mqtt.connectAsync(`mqtts://${host}:${port}`, {
    protocolVersion: 5, ca: fs.readFileSync(caPath), username: 'bms-test', password,
    reconnectPeriod: 0, connectTimeout: 5000,
  });

  try {
    const topic = 'bms/v1/bms-test/telemetry';
    const reading = {
      schema_version: 1,
      device_id: 'bms-test',
      sample_id: `mqtt-test-${Date.now()}`,
      measured_at: new Date().toISOString(),
      soc_pct: 78,
      pack_voltage_v: 51.82,
      pack_current_a: -4.25,
      mos_temperature_c: 33.4,
    };
    const options = { qos: 1, retain: false };
    await client.publishAsync(topic, JSON.stringify(reading), options);
    await client.publishAsync(topic, JSON.stringify({ ...reading, soc_pct: 90 }), options);
    await client.publishAsync(topic, JSON.stringify({ ...reading, sample_id: `${reading.sample_id}-invalid`, soc_pct: 101 }), options);
    console.log(`ID uji: ${reading.sample_id}`);
    console.log('Broker mengakui 3 pesan. Verifikasi 1 baris SOC 78 dan 0 baris berakhiran -invalid di Supabase.');
  } finally {
    await client.endAsync(true);
  }
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
