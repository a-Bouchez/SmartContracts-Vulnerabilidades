# herramientas/ — Salidas de Aiken y tabla de ExUnits para C5

Esta carpeta guarda las **salidas reales y completas** de `aiken check` y el resumen de ExUnits ejecutados sobre los validators de C5 dentro de la imagen de la cátedra (`curso-sc`, Aiken v1.1.21, `stdlib` v3.1.0, `fuzz` v2.2.0), como respaldo de los puntos 4, 5 y 6 del informe.

| Archivo | Qué contiene |
|---|---|
| `aiken_check_completo.txt` | Salida completa de `aiken check` sobre `faucet_fixed` (10 tests) y `faucet_vulnerable` (24 tests), incluyendo ExUnits, el contraejemplo `(1, 2)` del *property test* y el resumen de `0 errors, 0 warnings`. |
| `exunits_tabla.txt` | Tabla de ExUnits puras de validación para cada escenario (`costo_* - ctl_*`, descontando el armado de la transacción en el test) y su porcentaje frente a los límites del protocolo (16,5 M de memoria y 10.000 M de pasos de CPU). |
