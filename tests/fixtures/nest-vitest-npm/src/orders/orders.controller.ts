import {
  BadRequestException,
  Body,
  Controller,
  Get,
  NotFoundException,
  Param,
  ParseIntPipe,
  Post,
} from '@nestjs/common';
import { type Order, OrdersService } from './orders.service.js';

@Controller('orders')
export class OrdersController {
  constructor(private readonly orders: OrdersService) {}

  @Post()
  create(@Body() body: { sku?: unknown; quantity?: unknown } = {}): Order {
    const { sku, quantity } = body;
    if (typeof sku !== 'string' || sku === '') {
      throw new BadRequestException('sku is required');
    }
    if (
      typeof quantity !== 'number' ||
      !Number.isInteger(quantity) ||
      quantity < 1
    ) {
      throw new BadRequestException('quantity must be a positive integer');
    }
    return this.orders.create(sku, quantity);
  }

  @Get(':id')
  findOne(@Param('id', ParseIntPipe) id: number): Order {
    const order = this.orders.find(id);
    if (!order) throw new NotFoundException(`no order ${id}`);
    return order;
  }
}
