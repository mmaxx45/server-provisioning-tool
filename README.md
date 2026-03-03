# 🛡️ Server Provisioning Tool: Windows-to-Linux Remote Provisioning

Ein automatisiertes Remote-Provisioning- und Security-Hardening-Tool für frisch aufgesetzte Ubuntu/Debian-Server. Ausgeführt von einem Windows-Rechner via PowerShell, härtet dieses Skript den Zielserver und lockt automatisierte SSH-Brute-Force-Angreifer in eine klebrige Endlessh-Teergrube.

## 🌟 Features

* **Windows-Driven:** Vollständige Steuerung und Key-Generierung lokal auf deinem Windows-Rechner via PowerShell.
* **Dynamische SSH-Keys:** Generiert automatisch sichere Ed25519-Keys basierend auf dem neuen Hostnamen.
* **SSH-Hardening & Tarpit:** * Verlegt den echten SSH-Dienst auf einen Custom-Port.
  * Deaktiviert Root-Login und Passwort-Authentifizierung.
  * Installiert [Endlessh](https://github.com/skeeto/endlessh) auf Port 22, um Scanner und Bots in einer extrem langsamen, endlosen Verbindung gefangen zu halten.
* **Firewall & IPS:** Konfiguriert UFW (Uncomplicated Firewall) mit "Default Deny" und sichert den echten SSH-Port mit Fail2Ban ab.
* **System-Sicherheit:** Richtet automatische Sicherheitsupdates (`unattended-upgrades`) ein und sichert den Shared Memory (`/run/shm`).
* **Zero-Footprint Payload:** Das Linux-Skript räumt nach erfolgreicher Ausführung hinter sich auf.

## 🛠️ Voraussetzungen

**Lokal (Dein Rechner):**
* Windows 10 oder 11
* PowerShell 5.1 oder neuer
* Nativer Windows OpenSSH-Client (standardmäßig in Windows 10/11 vorinstalliert)

**Remote (Dein Server):**
* Frisch installiertes Ubuntu oder Debian
* Initialer SSH-Zugang per Passwort (meist als `root`)

## 🚀 Quick Start

1. **Repository klonen:**
   ```powershell
   git clone https://github.com/DEIN_USERNAME/tarpit-hardener.git
   cd tarpit-hardener
   ```

2. **Skript starten:**
   Führe das PowerShell-Skript aus:
   ```powershell
   .\deploy.ps1
   ```

3. **Interaktive Abfragen beantworten:**
   Das Skript wird dich nach den folgenden Dingen fragen:
   * IP-Adresse des Zielservers
   * Initialer Benutzername (z.B. `root`)
   * Gewünschter neuer Hostname
   * Neuer SSH-Port (z.B. `2222`)

4. **Passwort eingeben:**
   Da das Skript die nativen Windows-SSH-Befehle nutzt, wirst du während des Prozesses 2-3 Mal nach dem Server-Passwort gefragt (für das Kopieren der Dateien und das finale Ausführen der Payload).

5. **Zurücklehnen:**
   Sobald das Hardening-Skript läuft, übernimmt die Automatisierung. Am Ende testet das Skript automatisch die neue Verbindung mit deinem frisch generierten SSH-Key.

## 🏗️ Architektur

Dieses Tool besteht aus zwei Hauptkomponenten:
* `deploy.ps1`: Der **Orchestrator**. Läuft lokal auf Windows, fragt Parameter ab, generiert die Keys und lädt die Payload auf den Server hoch.
* `payload.sh`: Der **Worker**. Wird auf dem Linux-Server ausgeführt, setzt alle Hardening-Maßnahmen um, konfiguriert die Dienste und löscht sich am Ende selbst.

## ⚠️ Wichtiger Warnhinweis

**Bitte nutze dieses Skript NUR auf frisch aufgesetzten Servern!** Dieses Skript nimmt tiefgreifende Änderungen an den Netzwerkeinstellungen, der Firewall und dem SSH-Daemon vor. Wenn du es auf einem produktiven Server ausführst, auf dem bereits Dienste laufen, besteht ein hohes Risiko, dass du dich selbst aussperrst oder bestehende Container/Webseiten blockierst. 

*Use at your own risk!*

## 📜 Lizenz

Dieses Projekt ist unter der MIT-Lizenz lizenziert - siehe die [LICENSE](LICENSE) Datei für Details.
