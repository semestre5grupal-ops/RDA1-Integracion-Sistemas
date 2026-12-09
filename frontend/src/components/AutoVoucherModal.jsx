import { useState } from 'react';

export function AutoVoucherModal({ isOpen, onClose, reserva }) {
  if (!isOpen || !reserva) return null;

  const checkinDone = reserva.checkin_status === 'CHECKIN_COMPLETED';
  const [copied, setCopied] = useState(false);

  const pnr = reserva.pnr || reserva.order_id || 'CAR7849B';
  const vehiculo = reserva.vehiculo || { marca: 'Chevrolet', modelo: 'Spark GT', categoria: 'ECONOMICO', transmision: 'Manual' };
  const total = reserva.total_price?.total || reserva.total || 106.50;
  const cobertura = reserva.tipo_cobertura || 'BASICA';

  const handleCopyPnr = () => {
    navigator.clipboard?.writeText(pnr);
    setCopied(true);
    setTimeout(() => setCopied(false), 2000);
  };

  return (
    <div style={{
      position: 'fixed',
      top: 0,
      left: 0,
      right: 0,
      bottom: 0,
      backgroundColor: 'rgba(0, 0, 0, 0.65)',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      zIndex: 9999,
      padding: '20px'
    }}>
      <div style={{
        backgroundColor: '#fff',
        borderRadius: '12px',
        width: '100%',
        maxWidth: '720px',
        maxHeight: '90vh',
        overflowY: 'auto',
        boxShadow: '0 20px 40px rgba(0,0,0,0.3)',
        border: '1px solid #d0d7de',
        fontFamily: 'system-ui, -apple-system, sans-serif'
      }}>
        {/* Header Oficial Booking */}
        <div style={{
          backgroundColor: '#003580',
          color: 'white',
          padding: '20px 24px',
          borderTopLeftRadius: '11px',
          borderTopRightRadius: '11px',
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center'
        }}>
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
              <span style={{ fontSize: '1.4rem' }}>🚗</span>
              <h2 style={{ margin: 0, fontSize: '1.35rem', fontWeight: 700 }}>Voucher Digital de Alquiler de Auto</h2>
            </div>
            <p style={{ margin: '4px 0 0 0', fontSize: '0.85rem', color: '#b6d3ff' }}>
              Presenta este documento en el mostrador para retiro express de llaves
            </p>
          </div>
          <button
            onClick={onClose}
            style={{
              background: 'transparent',
              border: 'none',
              color: 'white',
              fontSize: '1.5rem',
              cursor: 'pointer',
              lineHeight: 1
            }}
          >
            ✕
          </button>
        </div>

        {/* Content Body */}
        <div style={{ padding: '24px' }}>
          
          {/* Top Banner PNR + QR */}
          <div style={{
            display: 'flex',
            flexWrap: 'wrap',
            gap: '20px',
            alignItems: 'center',
            justifyContent: 'space-between',
            background: '#f4f7fb',
            padding: '16px 20px',
            borderRadius: '8px',
            border: '1px solid #e1e8f0',
            marginBottom: '20px'
          }}>
            <div>
              <div style={{ fontSize: '0.8rem', color: '#555', textTransform: 'uppercase', letterSpacing: '0.5px' }}>
                Código Localizador (PNR):
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: '10px', marginTop: '4px' }}>
                <span style={{ fontSize: '1.7rem', fontWeight: 800, color: '#003580', letterSpacing: '1px' }}>
                  {pnr}
                </span>
                <button
                  onClick={handleCopyPnr}
                  style={{
                    background: '#e7f0fd',
                    border: '1px solid #006ce4',
                    color: '#006ce4',
                    padding: '4px 8px',
                    borderRadius: '4px',
                    fontSize: '0.75rem',
                    cursor: 'pointer',
                    fontWeight: 600
                  }}
                >
                  {copied ? '✓ Copiado' : 'Copiar'}
                </button>
              </div>

              <div style={{ marginTop: '10px' }}>
                {checkinDone ? (
                  <span style={{ background: '#e6f4ea', color: '#137333', padding: '4px 10px', borderRadius: '12px', fontSize: '0.82rem', fontWeight: 700 }}>
                    ✓ Check-in Express Confirmado
                  </span>
                ) : (
                  <span style={{ background: '#fef7e0', color: '#b06000', padding: '4px 10px', borderRadius: '12px', fontSize: '0.82rem', fontWeight: 600 }}>
                    ⏳ Check-in Online Pendiente
                  </span>
                )}
              </div>
            </div>
          </div>

          {/* Grid de Datos del Vehículo y Renta */}
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '16px', marginBottom: '20px' }}>
            
            {/* Tarjeta Vehículo */}
            <div style={{ background: '#fafafa', border: '1px solid #eee', borderRadius: '8px', padding: '14px' }}>
              <div style={{ fontSize: '0.85rem', fontWeight: 700, color: '#333', marginBottom: '8px', borderBottom: '1px solid #ddd', paddingBottom: '4px' }}>
                🚘 Vehículo Confirmado
              </div>
              <div style={{ fontSize: '1.05rem', fontWeight: 700, color: '#003580' }}>
                {vehiculo.marca} {vehiculo.modelo}
              </div>
              <div style={{ fontSize: '0.85rem', color: '#666', marginTop: '4px' }}>
                Categoría: <b>{vehiculo.categoria}</b> • Transmisión: <b>{vehiculo.transmision}</b>
              </div>
              <div style={{ fontSize: '0.85rem', color: '#008009', fontWeight: 600, marginTop: '6px' }}>
                ⛽ Política de combustible: Lleno a lleno
              </div>
              <div style={{ fontSize: '0.85rem', color: '#555', marginTop: '2px' }}>
                🛣️ Kilometraje: <b>Ilimitado</b>
              </div>
            </div>

            {/* Tarjeta Cobertura y Depósito */}
            <div style={{ background: '#fafafa', border: '1px solid #eee', borderRadius: '8px', padding: '14px' }}>
              <div style={{ fontSize: '0.85rem', fontWeight: 700, color: '#333', marginBottom: '8px', borderBottom: '1px solid #ddd', paddingBottom: '4px' }}>
                🛡️ Cobertura y Depósito
              </div>
              <div style={{ fontSize: '1rem', fontWeight: 700, color: cobertura === 'TOTAL' ? '#137333' : '#333' }}>
                {cobertura === 'TOTAL' ? 'Cobertura Total / Protección Premium' : 'Protección Básica'}
              </div>
              <div style={{ fontSize: '0.85rem', color: '#555', marginTop: '4px' }}>
                Franquicia por daños: <b>{cobertura === 'TOTAL' ? '$0.00 US$' : '$1,200.00 US$'}</b>
              </div>
              <div style={{ fontSize: '0.85rem', color: '#555', marginTop: '2px' }}>
                Depósito en tarjeta: <b>{cobertura === 'TOTAL' ? '$0.00 US$ (Exonerado)' : '$1,200.00 US$ retenido'}</b>
              </div>
              <div style={{ fontSize: '0.95rem', fontWeight: 700, color: '#003580', marginTop: '6px' }}>
                Total pagado: ${total} USD
              </div>
            </div>

          </div>

          {/* Checklist Obligatorio de Mostrador */}
          <div style={{ background: '#fefcf3', border: '1px solid #f6e05e', borderRadius: '8px', padding: '14px 18px', marginBottom: '20px' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.9rem', fontWeight: 700, color: '#975a16', marginBottom: '6px' }}>
              <span>⚠️</span> Requisitos Obligatorios al Retirar el Vehículo en Mostrador:
            </div>
            <ul style={{ margin: 0, paddingLeft: '20px', fontSize: '0.85rem', color: '#744210', lineHeight: 1.5 }}>
              <li><b>Licencia de conducir física original:</b> Con vigencia mayor a 1 año a nombre del titular.</li>
              <li><b>Documento de identidad oficial:</b> Cédula o Pasaporte físico vigente.</li>
              <li><b>Tarjeta de crédito física:</b> Con cupo disponible para el depósito (en caso de Protección Básica).</li>
            </ul>
          </div>

          {/* Actions */}
          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '12px', borderTop: '1px solid #eee', paddingTop: '16px' }}>
            <button
              onClick={onClose}
              style={{
                background: '#006ce4',
                border: 'none',
                color: 'white',
                padding: '9px 24px',
                borderRadius: '6px',
                fontWeight: 700,
                cursor: 'pointer'
              }}
            >
              Entendido / Cerrar
            </button>
          </div>

        </div>
      </div>
    </div>
  );
}
