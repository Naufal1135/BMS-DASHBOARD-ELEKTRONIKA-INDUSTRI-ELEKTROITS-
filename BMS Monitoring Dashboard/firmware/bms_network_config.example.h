#pragma once
#define BMS_NETWORK_CONFIGURED

static constexpr char BMS_WIFI_SSID[] = "SSID_WIFI";
static constexpr char BMS_WIFI_PASSWORD[] = "PASSWORD_WIFI";
static constexpr char BMS_MQTT_URI[] = "mqtts://ALAMAT_BROKER_LAN:8884";
static constexpr char BMS_MQTT_PASSWORD[] = "PASSWORD_MQTT_BMS_01";
static constexpr char BMS_MQTT_CA[] = R"PEM(
TEMPEL_ISI_BROKER_PEM
)PEM";
