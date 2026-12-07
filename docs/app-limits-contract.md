# Android uygulama limiti sözleşmesi

Veli panelinde tanımlanan günlük uygulama limitleri, Android ajanının çocuğa yerel bildirim göndermesi için kullanılır. Süre dolduktan sonra uygulama kullanılabilir. Bir öğrencinin tüm bağlı cihazları aynı limit listesini alır. Süre milisaniye cinsindendir ve gün `Europe/Istanbul` saat diliminde 00.00’da başlar.

## Limitleri oku

`GET /v1/limits` isteğinde `Authorization: Bearer <device_jwt>` gönderin. API, cihazı kayıtlı bağlantısından belirler.

Örnek `200 OK` ve `ETag: "42"`:

```json
{
  "version": 42,
  "timezone": "Europe/Istanbul",
  "limits": [
    {
      "package_name": "com.example.app",
      "app_label": "Örnek uygulama",
      "daily_limit_ms": 3600000,
      "enabled": true
    }
  ]
}
```

- `package_name` Android paket adıdır. `app_label` görüntüleme içindir ve `null` olabilir.
- `daily_limit_ms` 60.000 ile 86.400.000 arasındadır. Yalnızca `enabled=true` olan satırlar için limit bildirimi gönderin.
- Her başarılı ekleme, güncelleme veya silme sürümü değiştirir. Sürüm sayıları atlayabilir. Cihaz başka bir öğrenciye bağlanırsa sürüm azalabilir. Sürümü eşitlik kontrolünde kullanın.
- Cihaz bir öğrenciye bağlı değilse `200`, `version: 0` ve boş liste döner. Öğrenciye ait son limit silinirse boş liste yeni sürümle döner. Her `200` yanıtında yerel listeyi bütünüyle değiştirin.

## ETag ve bildirim akışı

- Son geçerli cevabın liste ve ETag değerini birlikte saklayın. Sonraki istekte `If-None-Match: "42"` gibi sunucunun verdiği başlığı aynen gönderin.
- `304 Not Modified` gövdesizdir. Saklanan listeyi kullanmaya devam edin. Yerel liste yoksa koşulsuz istek yapın.
- Mevcut `GET /v1/notifications/stream` akışı cihaz JWT’si ile açılır. `event: limits_changed` ve `data: {}` geldiğinde `GET /v1/limits` isteğini tekrar yapın. Bir limit değişikliği veya cihazın öğrenci bağlantısının değişmesi bu olayı üretir.
- Başlangıçta, akışın `ready` olayı geldiğinde ve yeniden bağlantıda da limitleri okuyun. Akış erişilemiyorsa koşullu isteklerle düzenli aralıklarla yeniden deneyin. Mevcut `notification` olayı ve bekleyen bildirimleri okuma/onaylama akışı sürer.
- `401` geçersiz, eksik veya iptal edilmiş cihaz kimliği anlamına gelir. Mevcut yeniden eşleştirme akışını izleyin. Ağ hatasında, hatalı yanıtta veya `5xx` döndüğünde son geçerli listeyi koruyun ve bekleme aralığını artırarak tekrar deneyin.

## Kullanım hesabı

Günlük uygulama süresi, `POST /v1/screen-time` isteğindeki `foreground_ms` ile aynı birikimli ön plan süresidir. Yeni limit sürümü, birikmiş kullanım süresini sıfırlamaz. Kullanım yüklemesinde `day` ve `timezone` alanlarını ölçümün İstanbul gününe göre gönderin. Sunucu, eski istemcilerin bildirdiği gün değerini saklar.

Veli paneli, aynı öğrenciye bağlı cihazların paket sürelerini toplar. Ajan, `GET /v1/limits` yanıtındaki eşiği cihazın kendi ölçtüğü ön plan süresiyle karşılaştırır.

## Yerel limit bildirimi

- Bugünkü birikimli kullanım, etkin bir paketin `daily_limit_ms` değerine ulaştığında veya bu değeri geçtiğinde çocuğun cihazında **“Günlük süre doldu”** yerel bildirimini gösterin.
- Son bildirimin İstanbul tarihini paket adına göre yerel olarak saklayın. Her cihazda, paket başına İstanbul takvim günü içinde en fazla bir süre sonu bildirimi gösterin. Ajan yeniden başlasa, liste yeniden alınsa veya limit gün içinde değişse bile aynı pakete o gün tekrar süre sonu bildirimi göndermeyin.
- İsteğe bağlı olarak süre henüz dolmadan, 5 dakika kaldığında bir ön uyarı gösterebilirsiniz. Ön uyarıyı da ayrı olarak paket ve gün başına bir kezle sınırlayın.
