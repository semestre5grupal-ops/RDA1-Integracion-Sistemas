import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../models/reserva.dart';
import '../../services/api_client.dart';
import '../../theme/booking_colors.dart';

class VoucherQrScreen extends StatefulWidget {
  final Reserva reserva;
  const VoucherQrScreen({super.key, required this.reserva});

  @override
  State<VoucherQrScreen> createState() => _VoucherQrScreenState();
}

class _VoucherQrScreenState extends State<VoucherQrScreen> {
  String? _signedQrToken;
  String? _expiresAt;
  bool _loadingQr = true;

  @override
  void initState() {
    super.initState();
    _solicitarQrFirmado();
  }

  Future<void> _solicitarQrFirmado() async {
    try {
      final pnr = widget.reserva.pnr ?? widget.reserva.id;
      final res = await ApiClient.post(
        '/reservas/voucher-qr/sign',
        body: {
          'reservaId': widget.reserva.id,
          'pnr': pnr,
          'vertical': widget.reserva.tipo,
        },
      );
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['token'] is String) {
          if (mounted) {
            setState(() {
              _signedQrToken = decoded['token'] as String;
              _expiresAt = decoded['expires_at']?.toString();
              _loadingQr = false;
            });
          }
          return;
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _loadingQr = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reserva = widget.reserva;
    final pnr = reserva.pnr ?? reserva.id;

    return Scaffold(
      backgroundColor: BookingColors.backgroundLight,
      appBar: AppBar(
        title: const Text('Comprobante de Reserva', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: BookingColors.primaryBlue,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              elevation: 3,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: BookingColors.successGreen.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check_circle_rounded, size: 48, color: BookingColors.successGreen),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'BOOKING CENTRAL',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: BookingColors.primaryBlue, letterSpacing: 1.5),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      reserva.servicioNombre,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: BookingColors.textDark),
                    ),
                    const SizedBox(height: 4),
                    if (reserva.proveedor != null && reserva.proveedor!.isNotEmpty)
                      Text(
                        'Operado por: ${reserva.proveedor}',
                        style: const TextStyle(color: BookingColors.textMuted, fontSize: 13),
                      ),
                    const Divider(height: 28),

                    // Caja destacada de Código PNR
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                      decoration: BoxDecoration(
                        color: BookingColors.actionBlue.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: BookingColors.actionBlue.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'CÓDIGO DE RESERVA / PNR',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: BookingColors.actionBlue, letterSpacing: 1.0),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            pnr,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, fontFamily: 'monospace', color: BookingColors.primaryBlue),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Código QR firmado criptográficamente (HMAC-SHA256 con expiración)
                    if (_loadingQr)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else if (_signedQrToken != null && _signedQrToken!.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: BookingColors.actionBlue.withValues(alpha: 0.2)),
                        ),
                        child: Column(
                          children: [
                            QrImageView(
                              data: _signedQrToken!,
                              version: QrVersions.auto,
                              size: 168,
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'QR verificado (HMAC-SHA256)',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: BookingColors.successGreen),
                            ),
                            if (_expiresAt != null)
                              Text(
                                'Vigencia hasta: ${_expiresAt!.substring(0, 16).replaceFirst('T', ' ')} UTC',
                                style: const TextStyle(fontSize: 10, color: BookingColors.textMuted),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Detalles del servicio
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(child: Text('Fecha de servicio:', style: TextStyle(color: BookingColors.textMuted, fontSize: 13))),
                        const SizedBox(width: 12),
                        Flexible(child: Text(reserva.fecha, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                      ],
                    ),
                    if (reserva.hora != null && reserva.hora!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Flexible(child: Text('Horario reservado:', style: TextStyle(color: BookingColors.textMuted, fontSize: 13))),
                          const SizedBox(width: 12),
                          Flexible(child: Text(reserva.hora!, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(child: Text('Total pagado:', style: TextStyle(color: BookingColors.textMuted, fontSize: 13))),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            'US\$ ${reserva.total.toStringAsFixed(2)}',
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: BookingColors.primaryBlue),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(child: Text('Estado:', style: TextStyle(color: BookingColors.textMuted, fontSize: 13))),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: reserva.esCancelada ? BookingColors.errorRed.withValues(alpha: 0.1) : BookingColors.successGreen.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              reserva.estadoDisplay,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold, color: reserva.esCancelada ? BookingColors.errorRed : BookingColors.successGreen),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 28),

                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: const [
                          Icon(Icons.info_outline, color: BookingColors.actionBlue, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Presenta tu código de reserva o tu cédula/pasaporte al presentarte con el operador.',
                              style: TextStyle(fontSize: 12, color: BookingColors.primaryBlue),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BookingColors.primaryBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text('Volver a mis reservas', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
