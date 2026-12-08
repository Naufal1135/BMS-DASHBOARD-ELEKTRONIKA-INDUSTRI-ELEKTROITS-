const adminHash = process.env.NODE_RED_ADMIN_HASH;
const credentialSecret = process.env.NODE_RED_CREDENTIAL_SECRET;

if (!adminHash || !credentialSecret) {
  throw new Error('Isi NODE_RED_ADMIN_HASH dan NODE_RED_CREDENTIAL_SECRET sebelum menjalankan Node-RED BMS.');
}

process.env.BMS_MQTT_HOST ||= '127.0.0.1';
process.env.BMS_MQTT_PORT ||= '8883';

module.exports = {
  uiHost: '127.0.0.1',
  uiPort: 1881,
  flowFile: 'flows.json',
  credentialSecret,
  adminAuth: {
    type: 'credentials',
    users: [{ username: 'admin-bms', password: adminHash, permissions: '*' }],
  },
};
