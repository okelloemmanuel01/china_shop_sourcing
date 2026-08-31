-- Legacy order status migration for seller-managed delivery flow
UPDATE orders SET order_status = 'awaiting_payment'
WHERE order_status IN ('pending') AND payment_status != 'paid';

UPDATE orders SET order_status = 'received'
WHERE order_status IN ('pending', 'confirmed') AND payment_status = 'paid';

UPDATE orders SET order_status = 'on_for_delivery'
WHERE order_status IN ('out_for_delivery', 'ready_for_delivery');

UPDATE users SET role = 'user' WHERE role = 'delivery';
