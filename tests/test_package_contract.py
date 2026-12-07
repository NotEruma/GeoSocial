from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
WINDOWS = ROOT / "scripts" / "windows"


class PackageContractTests(unittest.TestCase):
    def read(self, relative: str) -> str:
        return (ROOT / relative).read_text(encoding="utf-8-sig")

    def test_required_installer_files_exist(self):
        required = [
            "app/main.py",
            "Database/GeosocialDB.sql",
            "scripts/crear_admin.py",
            "scripts/windows/instalar-geosocial.ps1",
            "scripts/windows/inicializar-base-datos.ps1",
            "scripts/windows/iniciar-geosocial.ps1",
            "scripts/windows/abrir-geosocial.ps1",
            "scripts/windows/detener-geosocial.ps1",
            "scripts/windows/desinstalar-geosocial.ps1",
            "scripts/windows/generar-credenciales.ps1",
            "scripts/windows/guardar-credenciales.ps1",
            "scripts/windows/crear-configuracion.ps1",
            "scripts/windows/geosocial-bandeja.ps1",
        ]
        for relative in required:
            with self.subTest(path=relative):
                self.assertTrue((ROOT / relative).is_file())

    def test_no_local_secrets_or_initialized_cluster_are_packaged(self):
        forbidden = [
            ROOT / ".env",
            ROOT / "seguridad" / "Credenciales-iniciales.txt",
            ROOT / "runtime" / "postgresql" / "data" / "PG_VERSION",
        ]
        for path in forbidden:
            with self.subTest(path=path):
                self.assertFalse(path.exists())

    def test_installer_does_not_import_user_datasets_or_mirror_delete(self):
        text = self.read("scripts/windows/instalar-geosocial.ps1").lower()
        self.assertNotIn("importar_inegi_2020", text)
        self.assertNotIn("importar_resumen_eic2025", text)
        self.assertNotIn("eic2025_carga", text)
        self.assertNotRegex(text, r"robocopy[^\r\n]*/mir")
        self.assertRegex(text, r"robocopy[^\r\n]*/e(?:\s|$)")

    def test_initdb_timeout_preserves_password_file_if_worker_may_be_active(self):
        text = self.read("scripts/windows/inicializar-base-datos.ps1")
        self.assertIn("Stop-ScheduledTask", text)
        self.assertIn("Test-InitDbWorkerActive", text)
        self.assertIn("Remove-InitPasswordFileIfSafe", text)
        self.assertIn("Win32_Process", text)

    def test_pg_ctl_status_codes_are_not_collapsed(self):
        start = self.read("scripts/windows/iniciar-geosocial.ps1")
        stop = self.read("scripts/windows/detener-geosocial.ps1")
        uninstall = self.read("scripts/windows/desinstalar-geosocial.ps1")
        for name, text in (("start", start), ("stop", stop), ("uninstall", uninstall)):
            with self.subTest(script=name):
                self.assertTrue("-eq 3" in text or "-ne 3" in text)
                self.assertIn("-eq 0", text)

    def test_uninstaller_requires_package_marker_and_pgctl_to_verify_cluster(self):
        text = self.read("scripts/windows/desinstalar-geosocial.ps1")
        self.assertIn(".geosocial-package", text)
        self.assertIn("pg_ctl.exe is missing", text)
        self.assertIn("pg_ctl could not verify PostgreSQL state", text)

    def test_shortcuts_are_not_overwritten(self):
        text = self.read("scripts/windows/instalar-geosocial.ps1")
        self.assertIn("No se sobrescribirá", text)

    def test_initial_admin_password_is_fixed_and_temporary(self):
        generator = self.read("scripts/windows/generar-credenciales.ps1")
        saver = self.read("scripts/windows/guardar-credenciales.ps1")
        creator = self.read("scripts/crear_admin.py")
        self.assertIn('AdminPassword    = "Geosocial2026"', generator)
        self.assertIn("Contrasena inicial: Geosocial2026", saver)
        self.assertIn("debe_cambiar_password=True", creator)

    def test_tray_controller_is_installed_and_removed(self):
        installer = self.read("scripts/windows/instalar-geosocial.ps1")
        uninstaller = self.read("scripts/windows/desinstalar-geosocial.ps1")
        self.assertIn("geosocial-bandeja.ps1", installer)
        self.assertIn("CommonStartup", installer)
        self.assertIn("GeoSocial Bandeja.lnk", uninstaller)



    def test_start_shortcuts_open_browser_from_interactive_user_session(self):
        installer = self.read("scripts/windows/instalar-geosocial.ps1")
        opener = self.read("scripts/windows/abrir-geosocial.ps1")
        self.assertIn("$Shortcut.TargetPath = $PowerShellExe", installer)
        self.assertIn("$OpenScript", installer)
        self.assertIn("Start-ScheduledTask -TaskName $TaskName", opener)
        self.assertIn("Start-Process $Url", opener)

    def test_installer_offers_optional_start_now(self):
        setup = self.read("GeoSocial-Setup.iss")
        bootstrap = self.read("scripts/windows/instalador-inno-bootstrap.ps1")
        self.assertIn("Iniciar GeoSocial al finalizar la instalación y abrir el navegador", setup)
        self.assertIn("-StartNow", setup)
        self.assertIn("Start-ScheduledTask -TaskName 'GeoSocial-Iniciar'", bootstrap)
        self.assertIn("Start-Process 'http://127.0.0.1:8000'", bootstrap)

    def test_noninteractive_installer_opens_private_lan_firewall_rule(self):
        installer = self.read("scripts/windows/instalar-geosocial.ps1")
        bootstrap = self.read("scripts/windows/instalador-inno-bootstrap.ps1")
        self.assertIn("if ($NonInteractive)", installer)
        self.assertIn("$FirewallAnswer = 'S'", installer)
        self.assertIn("-Profile Private", installer)
        self.assertNotIn("-SkipFirewallPrompt", bootstrap)

    def test_tray_controller_logs_startup_and_is_started_after_install(self):
        tray = self.read("scripts/windows/geosocial-bandeja.ps1")
        bootstrap = self.read("scripts/windows/instalador-inno-bootstrap.ps1")
        self.assertIn("bandeja.log", tray)
        self.assertIn("NotifyIcon marcado como visible", tray)
        self.assertIn("geosocial-bandeja.ps1", bootstrap)
        self.assertIn("-STA -WindowStyle Hidden", bootstrap)

    def test_firewall_rule_is_removed_only_if_installer_created_it(self):
        installer = self.read("scripts/windows/instalar-geosocial.ps1")
        uninstaller = self.read("scripts/windows/desinstalar-geosocial.ps1")
        self.assertIn(".geosocial-firewall-rule-created", installer)
        self.assertIn(".geosocial-firewall-rule-created", uninstaller)

    def test_validation_scripts_exist(self):
        self.assertTrue((ROOT / "tests/windows/Validar-Paquete.ps1").is_file())
        self.assertTrue((ROOT / "tests/windows/Verificar-Instalacion.ps1").is_file())

    def test_same_setup_detects_existing_install_and_offers_two_uninstall_modes(self):
        setup = self.read("GeoSocial-Setup.iss")
        self.assertIn(".geosocial-package", setup)
        self.assertIn("UninstallKeepData", setup)
        self.assertIn("UninstallDeleteData", setup)
        self.assertIn("Desinstalar y conservar los datos", setup)
        self.assertIn("Desinstalar y eliminar todos los datos", setup)

    def test_complete_uninstall_requires_visible_exact_confirmation(self):
        setup = self.read("GeoSocial-Setup.iss")
        bootstrap = self.read("scripts/windows/instalador-inno-bootstrap.ps1")
        uninstaller = self.read("scripts/windows/desinstalar-geosocial.ps1")
        self.assertIn("escribe DELETE DATA", setup)
        self.assertIn("DeleteConfirmPage.Values[0] <> 'DELETE DATA'", setup)
        self.assertIn("-ConfirmDeleteData", bootstrap)
        self.assertIn("-ConfirmDeleteData", uninstaller)

    def test_uninstaller_has_noninteractive_keep_and_delete_modes(self):
        uninstaller = self.read("scripts/windows/desinstalar-geosocial.ps1")
        self.assertIn('ValidateSet("Prompt", "KeepData", "DeleteData")', uninstaller)
        self.assertIn("-Mode KeepData", self.read("scripts/windows/instalador-inno-bootstrap.ps1"))
        self.assertIn("-Mode DeleteData", self.read("scripts/windows/instalador-inno-bootstrap.ps1"))
        self.assertIn("Assert-GeoSocialTaskOwnership", uninstaller)

    def test_uninstall_wizard_uses_uninstall_language(self):
        setup = self.read("GeoSocial-Setup.iss")
        self.assertIn("Desinstalar - GeoSocial", setup)
        self.assertIn("Desinstalando GeoSocial y conservando los datos", setup)
        self.assertIn("Desinstalando GeoSocial y eliminando todos los datos", setup)


if __name__ == "__main__":
    unittest.main(verbosity=2)
