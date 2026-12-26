import type { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import type { App } from 'supertest/types.js';
import { AppModule } from './../src/app.module.js';

describe('orders (e2e)', () => {
  let app: INestApplication<App>;

  beforeEach(async () => {
    const module = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app = module.createNestApplication();
    await app.init();
  });

  afterEach(async () => {
    await app.close();
  });

  it('creates an order and returns it', async () => {
    await request(app.getHttpServer())
      .post('/orders')
      .send({ sku: 'A1', quantity: 2 })
      .expect(201, { id: 1, sku: 'A1', quantity: 2 });
    await request(app.getHttpServer()).get('/orders/1').expect(200);
  });

  it('refuses a quantity below one', () =>
    request(app.getHttpServer())
      .post('/orders')
      .send({ sku: 'A1', quantity: 0 })
      .expect(400));
});
