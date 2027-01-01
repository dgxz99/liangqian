/**
 * RESTful 接口层：对外暴露 HTTP 端点，负责参数绑定与校验、调用 Service、返回统一响应信封
 *
 * <p>统一遵循经典 4 动词（{@code GET}/{@code POST}/{@code PUT}/{@code DELETE}），不使用 {@code PATCH}
 * </p>
 */
package com.liangqian.server.api;
