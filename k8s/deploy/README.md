# Демонстрация стратегий развёртывания

Оставьте открытым [проброс порта Envoy на 8888](../README.md#доступ-через-envoy-gateway-в-minikube). В другом окне PowerShell из корня проекта выполните:

```powershell
cd k8s/deploy
$url = 'http://127.0.0.1:8888/version'
function Get-Version { (Invoke-RestMethod $url).version }
Get-Version
```

## 1. Rolling

```powershell
kubectl apply -f strategies/rolling/01-app-v1.yaml
kubectl -n library rollout status deployment/library
Get-Version
kubectl apply -f strategies/rolling/02-app-v2.yaml
kubectl -n library rollout status deployment/library
Get-Version
```

Ответ меняется с `v1.2.0` на `v2.0.0`. Чтобы увидеть замену подов по одному, перед применением второго файла запустите в отдельном окне `kubectl -n library get pods -l app=library -L version -w`.

## Подготовка для стратегий 2–5

Один раз поднимите обе версии:

```powershell
kubectl apply -f app
kubectl -n library rollout status deployment/library-v1
kubectl -n library rollout status deployment/library-v2
```

## 2. Blue/Green

```powershell
kubectl apply -f strategies/blue-green/httproute-green.yaml
Get-Version  # v1.2.0
kubectl apply -f strategies/blue-green/httproute-blue.yaml
Get-Version  # v2.0.0
kubectl apply -f strategies/blue-green/httproute-green.yaml
Get-Version  # откат на v1.2.0
```

## 3. Canary

После каждого шага посчитайте ответы по версиям.

```powershell
function Measure-Versions { 1..100 | ForEach-Object { Get-Version } | Group-Object | Select-Object Name, Count }
kubectl apply -f strategies/canary/httproute-90-10.yaml
Measure-Versions
kubectl apply -f strategies/canary/httproute-50-50.yaml
Measure-Versions
kubectl apply -f strategies/canary/httproute-0-100.yaml
Measure-Versions  # только v2.0.0
```

## 4. A/B

```powershell
kubectl apply -f strategies/ab/httproute-ab.yaml
Get-Version  # v1.2.0
(Invoke-RestMethod $url -Headers @{'x-user-group'='beta'}).version  # v2.0.0
```

## 5. Shadow

Клиент получает `v1.2.0`. В логах подов `library-v2` видны копии тех же запросов к `/version`.

```powershell
kubectl apply -f strategies/shadow/httproute-shadow.yaml
$since = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
1..5 | ForEach-Object { Get-Version }
kubectl -n library logs -l app=library-v2 --prefix --tail=-1 --since-time=$since | Select-String '/version'
```

## Возврат к состоянию до демонстрации

Сначала восстановите две реплики `library` и переключите маршрут Envoy обратно на их сервис:

```powershell
kubectl apply -f ../05-app.yaml
kubectl -n library rollout status deployment/library
kubectl apply -f gateway.yaml
kubectl -n library describe httproute/library
```

Когда у маршрута указан единственный backend `library:80`, а условия `Accepted` и `ResolvedRefs` равны `True` для текущего поколения (`Generation`), удалите демонстрационные Deployment и Service:

```powershell
kubectl delete -f app --ignore-not-found
kubectl -n library get deployment,service
(Invoke-RestMethod http://127.0.0.1:8888/version).version
```

Итог: у Deployment `library` готовность `2/2`, ресурсы `library-v1` и `library-v2` удалены, через Envoy приходит `v1.2.0`.
