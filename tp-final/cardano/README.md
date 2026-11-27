# cardano/ — C5: unbounded inputs (fragmentación del estado)

```bash
aiken check                # 34 tests en verde (Aiken v1.1.21, stdlib v3.1.0, fuzz v2.2.0)
./demo.sh                  # la demo de la presentación
```

| Archivo | Qué es |
|---|---|
| `validators/faucet_vulnerable.ak` | Faucet que controla el valor pero no la estructura. **Vulnerable.** Incluye el test que lo exhibe, la propiedad (`fail once`) y las mediciones de costo. |
| `validators/faucet_fixed.ak` | Fix: exactamente un input y un output del script. Mismos tests, resultado invertido. |
| `lib/faucet_helpers.ak` | Transacciones de prueba compartidas (las dos versiones se miden con las mismas). |
| `herramientas/` | Salida real de `aiken check` y tabla de ExUnits. |

Convención de tests: `vuln_*`/`fix_*` (comportamiento), `prop_*` (propiedades), `ctl_*` (control: sólo
arma la tx) y `costo_*` (arma y valida). Costo del validator = `costo_*` − `ctl_*`.

Verificado dentro de la imagen de la cátedra `curso-sc:amd64` (Aiken v1.1.21, stdlib v3.1.0, fuzz v2.2.0).
Desde `tp-final/` se puede correr con `./run-podman.sh bash -lc 'cd /curso/cardano && aiken check && ./demo.sh'` (usar `-t` en `podman run` para ver la tabla de ExUnits en lugar de JSON).
