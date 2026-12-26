import { Injectable } from '@nestjs/common';

export interface Order {
  id: number;
  sku: string;
  quantity: number;
}

@Injectable()
export class OrdersService {
  private readonly orders = new Map<number, Order>();

  create(sku: string, quantity: number): Order {
    const order = { id: this.orders.size + 1, sku, quantity };
    this.orders.set(order.id, order);
    return order;
  }

  find(id: number): Order | undefined {
    return this.orders.get(id);
  }
}
