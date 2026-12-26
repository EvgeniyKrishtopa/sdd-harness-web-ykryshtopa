import { OrdersService } from './orders.service.js';

describe('OrdersService', () => {
  it('finds the order it created', () => {
    const service = new OrdersService();
    const order = service.create('A1', 2);
    expect(service.find(order.id)).toEqual({ id: 1, sku: 'A1', quantity: 2 });
  });

  it('returns nothing for an unknown id', () => {
    expect(new OrdersService().find(7)).toBeUndefined();
  });
});
